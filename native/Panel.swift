import SwiftUI
struct QuickPanel:View {
    let name:String
    @ObservedObject var phone:Phone
    @EnvironmentObject var m:Dashboard
    @State private var query=""
    @State private var info=""
    @FocusState private var focused:Bool
    let names=["@rotation":"Rotation","@search":"Quick search","@palette":"Color palette","@power":"Power","@pins":"App shortcuts","@performance":"Performance","@sound":"Media controls","@recent":"Recent activity"]
    var c:Palette{m.colors}
    func next(_ f:@escaping ()->Void){m.sheet=nil;DispatchQueue.main.asyncAfter(deadline:.now()+0.22){f()}}
    var body:some View{
        VStack(alignment:.leading,spacing:17){
            HStack{Text(names[name] ?? "Pixel Flight Deck").font(.google(24,.semibold));Spacer();IconButton("xmark","Close"){m.sheet=nil}.keyboardShortcut(.cancelAction)}
            switch name {
            case "@search":search
            case "@power":
                Text("Restarting or stopping Android closes its apps. Save any work first.").foregroundStyle(c.sub)
                HStack{
                    Button("Start"){next{m.run{_=try await m.call("start")}}}.pill(true)
                    ForEach(["Restart","Stop"],id:\.self){title in
                        Button(title){next{m.confirmation=ActionRequest(title:title+" Android?",message:"Pixel Flight Deck will save a checkpoint first."){try await m.command(title.lowercased())}}}.pill()
                    }
                }
            case "@rotation":
                Text("Display \(m.display)  ·  "+info).foregroundStyle(c.sub).task{
                    let v=try? await m.call("display_info",["display":m.display]) as? ObjectMap
                    let r=v?["rotation"] as? String ?? ""
                    info=r=="free" ? "Auto-rotate":r
                }
                HStack{ForEach(["auto","0","90","180","270"],id:\.self){a in Button(a=="auto" ? "Auto":a+"°"){m.sheet=nil;m.rotate(a)}.pill(a=="auto")}}
            case "@sound":
                HStack{
                    Button("Quieter"){phone.key(25)}.pill()
                    Button("Louder"){phone.key(24)}.pill()
                    Button("Playback"){next{m.tool("media_control")}}.pill(true)
                }
            case "@palette":
                ScrollView{PalettePicker()}.scrollIndicators(.never).frame(height:min(410,(NSScreen.main?.visibleFrame.height ?? 780)-190))
            case "@performance":
                LazyVGrid(columns:[GridItem(.adaptive(minimum:150))]){
                    ForEach(["set_fps","set_animations","graphics","cpu","memory","thermal"],id:\.self){k in Button(k.replacingOccurrences(of:"_",with:" ").capitalized){next{m.tool(k)}}.pill()}
                }
            case "@recent":
                ScrollView{
                    let log=m.machine["log"] as? [ObjectMap] ?? []
                    if log.isEmpty{Text("No recent actions")}
                    ForEach(log.indices,id:\.self){i in HStack{Text(log[i]["name"] as? String ?? "");Spacer();Text((log[i]["ok"] as? Bool)==true ? "Done":"Failed")}.padding(7)}
                }.frame(height:300)
            default:
                Text("Pin up to three apps. Other slots fill automatically.").foregroundStyle(c.sub)
                ScrollView{ForEach(m.apps,id:\.self){a in
                    Button{if m.pins.contains(a[0]){m.pins.removeAll{$0==a[0]}}else if m.pins.count<3{m.pins.append(a[0])}}label:{
                        HStack{AppIcon(package:a[0],size:32);Text(a[1]);Spacer();Image(systemName:m.pins.contains(a[0]) ? "pin.fill":"pin")}.padding(8).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }}.frame(maxHeight:300)
            }
        }.padding(26).frame(width:name=="@palette" ? 576:482)
    }
    var entries:[String]{
        let values=Page.allCases.map{$0.rawValue}+m.apps.map{$0[1]}+["Rotation","Performance","Power","Dashboard settings","System status","Mac windows"]+m.tools.compactMap{($0["name"] as? String)?.replacingOccurrences(of:"avo_",with:"").replacingOccurrences(of:"_",with:" ").capitalized}
        return values.filter{query.isEmpty || $0.localizedCaseInsensitiveContains(query.replacingOccurrences(of:"_",with:" "))}
    }
    var search:some View{
        VStack{
            TextField("Search apps, actions and tools",text:$query).textFieldStyle(.plain).font(.google(17)).padding(13).background(c.soft,in:Capsule()).focused($focused).onAppear{focused=true}.onSubmit{if let hit=entries.first{choose(hit)}}
            ScrollView{LazyVStack(alignment:.leading){
                if entries.isEmpty {Text("No matches").padding()}
                ForEach(Array(entries.enumerated()),id:\.offset){_,hit in
                    Button{choose(hit)}label:{HStack{Image(systemName:"magnifyingglass");Text(hit);Spacer();Image(systemName:"arrow.up.right")}.padding(10).contentShape(Rectangle())}.buttonStyle(.plain)
                }
            }}.frame(height:340)
        }
    }
    func choose(_ hit:String){
        next{
            if let page=Page(rawValue:hit){m.page=page}
            else if let a=m.apps.first(where:{$0[1]==hit}){m.launch(a[0])}
            else if let key=["System status":"@status","Mac windows":"@windows","Rotation":"@rotation","Performance":"@performance","Power":"@power","Dashboard settings":"@settings"][hit]{m.tool(key)}
            else{m.tool(hit.lowercased().replacingOccurrences(of:" ",with:"_"))}
        }
    }
}
