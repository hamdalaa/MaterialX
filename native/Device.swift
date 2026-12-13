import SwiftUI

struct DevicePage:View {
    @EnvironmentObject var model:Dashboard
    @ObservedObject var phone:Phone
    @ObservedObject var game:GameControls
    @Environment(\.accessibilityReduceMotion) var reduced
    var focus:Bool
    var compact:Bool
    var height:CGFloat
    private var c:Palette{model.colors}
    private var landscape:Bool{phone.size.width>phone.size.height}
    private var selectedName:String{
        if model.display==0{return "Main display"}
        let pkg=model.views.first{$0["display"] as? Int == model.display}?["package"] as? String
        return model.apps.first{$0[0]==pkg}?[1] ?? "Display \(model.display)"
    }
    var body:some View {
        let layout=compact ? AnyLayout(VStackLayout(spacing:16)):AnyLayout(HStackLayout(alignment:.top,spacing:18))
        layout {
            stage.frame(height:height)
            if !focus{
                VStack(spacing:14){performance;actions;shortcuts}
                  .frame(width:compact ? nil:widthForCards,height:compact ? nil:height,alignment:.top)
                  .transition(.opacity.combined(with:.offset(x:compact ? 0:16,y:compact ? 10:0)))
            }
        }
    }
    var widthForCards:CGFloat
    var contentWidth:CGFloat
    private var stage:some View{
        // Resolve the target geometry once. SwiftUI can then interpolate frames
        // without rebuilding the whole control surface at every animation tick.
        let width=compact || focus ? contentWidth:contentWidth-widthForCards-18
        let size=CGSize(width:width,height:height)
        let vertical = !landscape && size.width>490 && size.height>495
        let sideSpace=(size.width-(size.height-46)*phone.size.width/phone.size.height)/2
        let stack=vertical && sideSpace>=202
        let top:CGFloat=stack ? 23:76
        let bottom:CGFloat=stack ? 23:vertical ? 55:size.width>=710 ? 76:110
        let h=min(max(60,size.height-top-bottom),max(60,size.width-(vertical ? 148:46))*phone.size.height/phone.size.width)
        return ZStack{
            DeskPattern(pattern:model.pattern,c:c).frame(width:size.width,height:size.height).clipped()
            if model.detached {
                VStack(spacing:13){
                    Image(systemName:"macwindow.on.rectangle").font(.system(size:32)).foregroundStyle(c.accent)
                    Text("Phone in a separate window").font(.google(20,.semibold))
                    HStack{
                        Button("Bring to front"){model.phoneWindow.show()}.pill()
                        Button("Dock phone"){model.phoneWindow.dock()}.pill(true)
                    }
                }.padding(26).background(c.panel,in:RoundedRectangle(cornerRadius:29))
            }else if model.running && !model.views.isEmpty {
                PlayScreen(phone:phone,game:game).frame(width:h*phone.size.width/phone.size.height,height:h)
                    .background(Color.black).clipShape(RoundedRectangle(cornerRadius:25))
                    .padding(6).background{
                        RoundedRectangle(cornerRadius:31).fill(Color(white:0.075))
                            .shadow(color:.black.opacity(0.2),radius:12,y:6)
                    }
                    .overlay(RoundedRectangle(cornerRadius:31).strokeBorder(Color(white:0.32),lineWidth:1.7))
                    .position(x:size.width/2,y:(size.height+top-bottom)/2)
                rail(vertical).position(x:vertical ? size.width-43:size.width/2,y:vertical ? size.height/2:size.height-(size.width>=710 ? 39:76))
            }else{
                Button(model.running ? "Reconnect":"Start Android",systemImage:"play.fill"){
                    model.run{_=try await model.call("start")}
                }.pill(true)
            }
            VStack{
                HStack{
                    Menu{
                        ForEach(model.views.compactMap{$0["display"] as? Int},id:\.self){n in
                            let pkg=model.views.first{$0["display"] as? Int == n}?["package"] as? String
                            let app=model.apps.first{$0[0]==pkg}?[1] ?? "Display"
                            Button(n==0 ? "Main display":"\(app) · \(n)"){model.display=n}
                        }
                    }label:{Label(selectedName,systemImage:"iphone").lineLimit(1).font(.google(14,.medium))}
                    .menuStyle(.borderlessButton).frame(maxWidth:stack ? 137:125).padding(.horizontal,13).frame(height:44).background(c.panel.opacity(0.96),in:Capsule())
                    Spacer(minLength:4)
                    if !stack && !model.detached{
                        workspaceActions(stacked:false,labeled:size.width>=684)
                        Spacer(minLength:4)
                    }
                    HStack(spacing:2){
                        IconButton("camera","Save screenshot"){model.capture()}
                        IconButton("macwindow","Android app windows"){model.tool("@windows")}
                        if !model.detached{IconButton(focus ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right",focus ? "Exit focus mode":"Focus on device"){phone.fullscreen.toggle()}}
                    }.padding(4).background(c.panel.opacity(0.96),in:Capsule())
                }.padding(.horizontal,16).padding(.top,14)
                if stack && !model.detached{
                    workspaceActions(stacked:true,labeled:true).frame(maxWidth:.infinity,alignment:.leading).padding(.leading,16)
                }
                Spacer()
                if game.editing && !model.detached{
                    EditBar(game:game).frame(maxWidth:.infinity,alignment:stack || (!vertical && size.width>=710) ? .leading:.center)
                        .padding(.leading,stack || (!vertical && size.width>=710) ? 12:0).padding(.bottom,12)
                }else{
                    let left=stack || (!vertical && size.width>=710)
                    HStack(spacing:7){
                        Circle().fill(phone.paused ? Color.orange:c.green).frame(width:7,height:7)
                        Text(phone.status).font(.google(12,.medium))
                        Button{phone.pause()}label:{Image(systemName:phone.paused ? "play.fill":"pause.fill").frame(width:23,height:24)}.buttonStyle(.plain).help(phone.paused ? "Resume":"Pause")
                    }.padding(.leading,12).padding(.trailing,5).padding(.vertical,4)
                    .background(c.panel.opacity(0.97),in:Capsule())
                    .frame(maxWidth:.infinity,alignment:left ? .leading:.center)
                    .padding(.leading,left ? 16:0).padding(.bottom,left ? 18:8)
                }
            }
        }.frame(width:size.width,height:size.height).clipShape(RoundedRectangle(cornerRadius:33))
    }
    private func workspaceActions(stacked:Bool,labeled:Bool)->some View{
        let layout=stacked ? AnyLayout(VStackLayout(spacing:3)):AnyLayout(HStackLayout(spacing:3))
        return layout{
            GameButton(game:game,labeled:labeled)
            Button{model.toggleWindow()}label:{
                HStack(spacing:7){
                    Image(systemName:"macwindow.on.rectangle").font(.system(size:16,weight:.medium))
                    if labeled{Text("Phone window").font(.google(13,.semibold))}
                }.padding(.horizontal,labeled ? 12:0).frame(width:labeled ? 153:37,height:37)
                    .foregroundStyle(c["intense"]).background(c.tint,in:Capsule())
            }.buttonStyle(Feel()).help("Open phone window  ⇧⌘P").accessibilityLabel("Open phone window")
        }.padding(5).background(c.panel.opacity(0.97),in:RoundedRectangle(cornerRadius:24))
    }
    func rail(_ vertical:Bool)->some View{
        let layout=vertical ? AnyLayout(VStackLayout(spacing:5)):AnyLayout(HStackLayout(spacing:5))
        return layout{
            IconButton("chevron.left","Back"){phone.key(4)}
            IconButton("house","Home"){phone.key(3)}
            IconButton("square","Recent apps"){phone.key(187)}
            Rectangle().fill(c.line).frame(width:vertical ? 24:1,height:vertical ? 1:24)
            IconButton("rotate.right","Rotation"){model.tool("@rotation")}
            IconButton("keyboard","Send text"){model.tool("type",["display":model.display])}
            IconButton("speaker.wave.2","Media controls"){model.tool("@sound")}
        }.padding(6).background(c.panel.opacity(0.96),in:Capsule())
    }
    private var performance:some View{
        VStack(alignment:.leading,spacing:12){
            HStack{Text("Performance").font(.google(19,.semibold));Spacer();IconButton("slider.horizontal.3","Performance settings"){model.tool("@performance")}}
            HStack(spacing:10){metric(0);metric(1)}
            HStack{
                Text("Renderer")
                Text((model.status["renderer"] as? ObjectMap)?["mode"] as? String ?? "—").textCase(.uppercase).foregroundStyle(c.ink)
                Spacer()
                Text("Frame cap")
                Text("\(model.machine["fps"] as? Int ?? 0) FPS").foregroundStyle(c.ink)
            }.font(.google(13,.medium)).foregroundStyle(c.sub)
        }.panel(18)
    }
    func metric(_ i:Int)->some View{
        let color=c[i==0 ? "chart":"chart2"]
        let values=(model.machine["stats"] as? [[Double]] ?? []).compactMap{$0.count>i ? $0[i]:nil}
        let value=values.last.map{i==0 ? String(format:"%.1f%%",$0):String(format:"%.2f GB",$0/1024)} ?? "—"
        return VStack(alignment:.leading,spacing:3){
            Label(i==0 ? "CPU usage":"Memory",systemImage:i==0 ? "cpu":"memorychip").font(.google(13,.medium))
            Text(value).font(.google(25,.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(.numericText()).animation(reduced ? nil:.snappy(duration:0.28),value:value)
            Canvas {ctx,sz in
                guard !values.isEmpty else{return}
                let maxY=max(values.max() ?? 1,i==0 ? 15:256)*1.08
                var line=Path()
                var previous=CGPoint.zero
                for (j,x) in values.enumerated(){
                    let p=CGPoint(x:sz.width*Double(j)/Double(max(1,values.count-1)),y:sz.height*(1-x/maxY))
                    if j==0{line.move(to:p)}else{
                        let middle=(p.x+previous.x)/2
                        line.addCurve(to:p,control1:CGPoint(x:middle,y:previous.y),control2:CGPoint(x:middle,y:p.y))
                    }
                    previous=p
                }
                ctx.stroke(line,with:.color(color),style:StrokeStyle(lineWidth:2.2,lineJoin:.round))
                ctx.fill(Path(ellipseIn:CGRect(x:previous.x-3,y:previous.y-3,width:6,height:6)),with:.color(color))
                if values.count<2{return}
                line.addLine(to:CGPoint(x:sz.width,y:sz.height));line.addLine(to:CGPoint(x:0,y:sz.height));line.closeSubpath()
                ctx.fill(line,with:.linearGradient(Gradient(colors:[color.opacity(0.24),.clear]),startPoint:.zero,endPoint:CGPoint(x:0,y:sz.height)))
            }.frame(height:36)
        }.padding(13).frame(maxWidth:.infinity,alignment:.leading).background(color.opacity(0.085),in:RoundedRectangle(cornerRadius:19))
    }
    private var actions:some View{
        VStack(alignment:.leading,spacing:12){
            Text("Quick actions").font(.google(19,.semibold))
            Grid(horizontalSpacing:8,verticalSpacing:8){
                GridRow{
                    tile("rotate.right","Rotation",landscape ? "Landscape":"Portrait",false){model.tool("@rotation")}
                    tile("checkmark.shield","Root",model.machine["root"] is ObjectMap ? (model.root ? "On":"Off"):"Check",model.root){model.toggleRoot()}
                }
                GridRow{
                    tile(model.wifi ? "wifi":"wifi.slash","Wi-Fi",model.wifi ? "On":"Off",model.wifi){model.toggleWifi()}
                    tile("shippingbox","Add APK","From file",false){model.upload()}
                }
            }
        }.panel(18)
    }
    func tile(_ icon:String,_ name:String,_ detail:String,_ active:Bool,_ action:@escaping ()->Void)->some View{
        Button(action:action){
            HStack(spacing:11){
                Image(systemName:icon).font(.system(size:19,weight:.medium)).frame(width:34,height:34).background(active ? c.accent:c.panel,in:Circle()).foregroundStyle(active ? c["on"]:c.ink)
                VStack(alignment:.leading,spacing:1){Text(name).font(.google(15,.semibold));Text(detail).font(.google(12)).foregroundStyle(c.sub)}
            }.padding(.horizontal,10).frame(maxWidth:.infinity,minHeight:57,alignment:.leading).background(active ? c.tint:c.soft,in:RoundedRectangle(cornerRadius:active ? 28:18))
        }.buttonStyle(Feel())
    }
    private var shortcuts:some View{
        let apps=model.pins.compactMap{pkg in model.apps.first{$0[0]==pkg}}+model.apps.filter{!model.pins.contains($0[0])}
        return VStack(alignment:.leading,spacing:6){
            HStack{
                Text("App shortcuts").font(.google(19,.semibold));Spacer()
                IconButton("slider.horizontal.3","Choose app shortcuts"){model.tool("@pins")}
                Button("All apps →"){model.page = .apps}.buttonStyle(.plain).foregroundStyle(c.accent)
            }
            if apps.isEmpty{Text("No installed apps").foregroundStyle(c.sub)}
            ForEach(Array(apps.prefix(3)),id:\.self){row in
                let open=model.views.contains{$0["package"] as? String==row[0]}
                HStack(spacing:12){
                    AppIcon(package:row[0],size:35)
                    VStack(alignment:.leading,spacing:2){
                        Text(row[1]).font(.google(15,.medium)).lineLimit(1)
                        if row.count>2 {Text("v"+row[2]).font(.google(12)).foregroundStyle(c.sub)}
                    }
                    Spacer()
                    Button(open ? "Show":"Open"){model.launch(row[0])}.pill()
                }.frame(minHeight:44,maxHeight:69)
                if row != apps.prefix(3).last {Divider()}
            }
        }.frame(maxHeight:compact ? nil:.infinity,alignment:.top).panel(18)
    }
}
