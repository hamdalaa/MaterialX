import SwiftUI

struct SystemOverview:View{
    @EnvironmentObject var m:Dashboard
    @Environment(\.dismiss) var dismiss
    @State private var apps=[ObjectMap]()
    @State private var usage=[ObjectMap]()
    var selection:String
    private var c:Palette{m.colors}
    private var days:[String]{
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"en_US_POSIX")
        formatter.dateFormat="yyyy-MM-dd"
        return (-6...0).compactMap{Calendar.current.date(byAdding:.day,value:$0,to:Date())}.map{formatter.string(from:$0)}
    }
    private func load(){
        func records(_ name:String)->[ObjectMap]{
            let url=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Avo/"+name+".json")
            guard let d=try? Data(contentsOf:url) else{return []}
            return (try? JSONSerialization.jsonObject(with:d)) as? [ObjectMap] ?? []
        }
        apps=records("apps");usage=records("usage")
    }
    var body:some View{
        VStack(alignment:.leading,spacing:14){
            HStack{
                Text(selection.isEmpty ? "System status":"App usage").font(.google(25,.semibold))
                Spacer()
                IconButton("arrow.clockwise","Refresh"){load();Task{await m.refresh()}}
                IconButton("xmark","Close"){dismiss()}.keyboardShortcut(.cancelAction)
            }
            if selection.isEmpty{
                HStack{
                    Label(m.running ? "Running":"Offline",systemImage:"circle.fill").foregroundStyle(c.green)
                    Spacer()
                    Text("\(m.views.count) displays  ·  \(m.apps.count) apps  ·  \(m.tools.count) tools")
                }.panel(17)
            }
            Text("Last 7 days in Android windows").font(.google(15,.medium)).foregroundStyle(c.sub)
            ScrollView{
                VStack(spacing:12){
                    ForEach(m.apps.filter{selection.isEmpty || $0[0]==selection},id:\.self){row in card(row)}
                }
            }.scrollIndicators(.never)
            Text("The emulator records foreground time for its Mac windows. Average FPS appears after one minute of counted activity.").foregroundStyle(c.sub).font(.google(12))
        }.padding(24).frame(width:615,height:selection.isEmpty ? 580:380).onAppear{load()}
    }
    func card(_ row:[String])->some View{
        let pkg=row[0],meta=apps.first{$0["package"] as? String==pkg}
        let data=usage.first{$0["package"] as? String==pkg}?["days"] as? [ObjectMap] ?? []
        let dates=days
        let week=dates.map{day in data.first{$0["date"] as? String==day} ?? [:]}
        let seconds: [Double] = week.map { $0["foregroundSeconds"] as? Double ?? 0 }
        let peak = max(1.0, seconds.max() ?? 0)
        let heights = seconds.map { CGFloat(max(3.0, 42.0 * $0 / peak)) }
        let total=Int(seconds.reduce(0,+))
        let count=week.reduce(0){$0+($1["sessions"] as? Int ?? 0)}
        let frames=week.reduce(0){$0+($1["frames"] as? Int ?? 0)}
        let measured=week.filter{($0["frames"] as? Int ?? 0)>0}.reduce(0.0){$0+($1["foregroundSeconds"] as? Double ?? 0)}
        return VStack(alignment:.leading,spacing:13){
            HStack{
                AppIcon(package:pkg,size:38)
                VStack(alignment:.leading){
                    Text(row[1]).font(.google(17,.semibold))
                    Text(pkg).font(.google(12)).foregroundStyle(c.sub).textSelection(.enabled)
                }
                Spacer()
                if let bytes=meta?["sizeBytes"] as? Int64{Text(ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file)).foregroundStyle(c.sub)}
                Button("Open"){dismiss();m.launch(pkg)}.pill()
            }
            HStack(spacing:12){
                HStack(alignment:.bottom,spacing:4){
                    ForEach(dates.indices, id: \.self) { i in
                        Capsule()
                            .fill(c.accent)
                            .frame(width: 10, height: heights[i])
                            .help("\(dates[i]) · \(Int(seconds[i])) seconds")
                    }
                }.frame(height:42,alignment:.bottom)
                Spacer()
                Text("\(total/3600)h \((total/60)%60)m")
                Divider().frame(height:16)
                Text("\(count) sessions")
                Divider().frame(height:16)
                Text(measured>=60 ? String(format:"%.1f FPS",Double(frames)/measured):"— FPS")
            }.font(.google(14,.medium))
        }.panel(17)
    }
}
