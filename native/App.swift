import SwiftUI
import CoreText

@main struct PixelFlightDeck:App {
    @Environment(\.openWindow) var openWindow
    @StateObject var model=Dashboard()
    init(){
        signal(SIGPIPE,SIG_IGN)
        if let url=Bundle.main.url(forResource:"GoogleSansFlex",withExtension:"ttf"){
            CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil)
        }
    }
    var body:some Scene{
        Window("Pixel Flight Deck",id:"dashboard"){
            DashboardView(phone:model.phone)
                .environmentObject(model).font(.google(14)).tint(model.colors.accent)
                .preferredColorScheme(model.dark ? .dark:.light)
                .scrollIndicators(.never)
                .frame(minWidth:710,minHeight:575)
                .task {
                    NSApp.activate(ignoringOtherApps:true)
                    #if VERIFY
                    await verifyNative(model)
                    #else
                    if model.openPhone && !model.detached{model.phoneWindow.show()}
                    while !Task.isCancelled {
                        if model.visible{await model.refresh()}
                        try? await Task.sleep(for:.milliseconds(3500))
                    }
                    #endif
                }
                .onDisappear{model.visible=false}
                .onAppear{model.visible=true;model.reopenDashboard={openWindow(id:"dashboard")}}
                .onReceive(NotificationCenter.default.publisher(for:NSWindow.didMiniaturizeNotification)){note in
                    if (note.object as? NSWindow)?.title=="Pixel Flight Deck"{model.visible=false}
                }
                .onReceive(NotificationCenter.default.publisher(for:NSWindow.didDeminiaturizeNotification)){note in
                    if (note.object as? NSWindow)?.title=="Pixel Flight Deck"{model.visible=true}
                }
                .onReceive(NotificationCenter.default.publisher(for:NSApplication.didHideNotification)){_ in model.visible=false}
                .onReceive(NotificationCenter.default.publisher(for:NSApplication.didUnhideNotification)){_ in model.visible=true}
                .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)){_ in model.phone.stop()}
        }
        .defaultSize(width:1300,height:930).windowStyle(.hiddenTitleBar)
        .commands{
            CommandGroup(replacing:.appSettings){Button("Settings…"){model.tool("@settings")}.keyboardShortcut(",")}
            CommandMenu("Device"){
                Button(model.detached ? "Return phone to dashboard":"Open phone window"){model.toggleWindow()}.keyboardShortcut("p",modifiers:[.command,.shift])
                Button("Toggle game controls"){model.toggleControls()}.keyboardShortcut("k",modifiers:[.command,.shift])
                Divider()
                Button("Separate mirror"){model.run{try await model.command("mirror")}}
                Button("Toggle always on top"){
                    guard let w=NSApp.windows.first(where:{$0.title=="Pixel Flight Deck"}) else{return}
                    w.level = w.level == .floating ? .normal:.floating
                }
                Button("System status…"){model.tool("@status")}
                Button("Device settings…"){model.tool("@settings")}
                Button("Android app windows…"){model.tool("@windows")}
                Button("Open Android library"){NSWorkspace.shared.open(AvoCLI.app)}
                Button("Install Android package…"){model.importPackage()}
                Divider()
                Button("Quick search"){model.tool("@search")}.keyboardShortcut("k")
                Button("Focus on device"){if model.detached{model.phoneWindow.window?.toggleFullScreen(nil)}else{if model.page != .device{model.page = .device};model.phone.fullscreen.toggle()}}.keyboardShortcut("f",modifiers:[.command,.shift])
                Button("Screenshot"){model.capture()}.keyboardShortcut("s",modifiers:[.command,.shift])
                Button("Back"){model.phone.key(4)}.keyboardShortcut("[")
                Button("Home"){model.phone.key(3)}.keyboardShortcut("h",modifiers:[.command,.shift])
                Divider()
                ForEach(Page.allCases){page in Button(page.rawValue){model.page=page}.keyboardShortcut(KeyEquivalent(Character(String((Page.allCases.firstIndex(of:page) ?? 0)+1))))}
            }
        }
    }
}

struct DashboardView:View {
    @EnvironmentObject var m:Dashboard
    @ObservedObject var phone:Phone
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var focusLayout=false
    @State private var switchingLayout=false
    @Namespace var tabs
    private var paletteOpen:Bool{m.sheet?.name=="@palette"}
    private var modal:Binding<OverlayItem?>{
        Binding(get:{paletteOpen ? nil:m.sheet},set:{if !paletteOpen{m.sheet=$0}})
    }
    var c:Palette{m.colors}
    var body:some View{
        GeometryReader {g in
            let width=min(1264,g.size.width*0.935)
            let focus=focusLayout && m.page == .device && !m.detached
            VStack(spacing:0) {
                if !focus{bar(width).frame(width:width,height:66).padding(.top,9)}
                if !m.offline.isEmpty{Text(m.offline).foregroundStyle(c.danger).padding(8)}
                ZStack(alignment:.top){
                    ScrollView(.vertical){
                        VStack(alignment:.leading,spacing:17){
                            if !focus{heading.padding(.top,12)}
                            switch m.page{
                            case .device:
                                DevicePage(phone:phone,game:phone.game,focus:focus,compact:width<900,height:focus ? g.size.height-20:max(width<900 ? 365:690,g.size.height-207),widthForCards:min(448,width*0.38),contentWidth:focus ? g.size.width-20:width)
                            case .apps:AppsPage()
                            case .network:NetworkPage()
                            case .recovery:RecoveryPage()
                            case .tools:ToolLibrary()
                            }
                        }.frame(width:focus ? g.size.width-20:width,alignment:.topLeading).padding(.vertical,focus ? 10:12)
                    }.frame(maxWidth:.infinity).scrollIndicators(.never).id(m.page)
                    .transition(.asymmetric(insertion:.opacity.combined(with:.offset(y:8)),removal:.opacity))
                }.animation(reduced ? nil:.easeOut(duration:0.21),value:m.page)
            }.frame(maxWidth:.infinity,maxHeight:.infinity).background(c.bg)
            .opacity(switchingLayout ? 0:1)
            .allowsHitTesting(!switchingLayout)
            .background(c.bg)
            .task(id:phone.fullscreen){
                // Fade through the layout change instead of resizing the decoder surface every frame.
                let target=phone.fullscreen
                guard !reduced,target != focusLayout else{
                    focusLayout=target;switchingLayout=false;return
                }
                phone.game.surface?.cancelInput()
                withAnimation(.easeOut(duration:0.10)){switchingLayout=true}
                do{try await Task.sleep(for:.milliseconds(100))}catch{return}
                focusLayout=target
                await Task.yield()
                guard !Task.isCancelled else{return}
                withAnimation(.easeOut(duration:0.17)){switchingLayout=false}
            }
        }
        .dropDestination(for:URL.self){urls,_ in
            guard urls.count==1,let file=urls.first else{return false}
            m.reviewPackage(file);return true
        }
        .overlay(alignment:.bottom){
            if !m.message.isEmpty{Text(m.message).padding(15).foregroundStyle(c.bg).background(c.ink,in:Capsule()).padding(.bottom,25).transition(.move(edge:.bottom).combined(with:.opacity))}
        }.foregroundStyle(c.ink)
        .animation(reduced ? nil:.snappy(duration:0.23),value:m.message)
        .animation(reduced ? nil:.easeOut(duration:0.2),value:m.dark)
        .disabled(paletteOpen)
        .allowsHitTesting(!paletteOpen)
        .accessibilityHidden(paletteOpen)
        .overlay{
            ZStack{
                if paletteOpen{
                    Color.black.opacity(0.44).ignoresSafeArea().onTapGesture{m.sheet=nil}
                        .transition(.opacity)
                    QuickPanel(name:"@palette",phone:phone)
                        .foregroundStyle(c.ink).background(c.panel,in:RoundedRectangle(cornerRadius:32))
                        .shadow(color:.black.opacity(0.18),radius:24,y:10)
                        .transition(.opacity.combined(with:.scale(scale:0.97)))
                }
            }.animation(reduced ? nil:.easeOut(duration:0.2),value:paletteOpen)
        }
        .onDisappear{if paletteOpen{m.sheet=nil;phone.game.blocked=false}}
        .onChange(of:paletteOpen){_,open in
            guard !m.detached else{return}
            phone.game.blocked=open
            if open{
                phone.game.surface?.cancelInput()
                phone.game.surface?.window?.makeFirstResponder(nil)
            }else{phone.game.focus()}
        }
        .sheet(item:modal){item in
            Group{
                if item.name=="@settings"{AvoPreferences(section:item.args["section"] as? String ?? "general")}
                else if item.name=="@status"{SystemOverview(selection:item.args["package"] as? String ?? "")}
                else if item.name=="@windows"{WindowFeatures()}
                else if item.name.hasPrefix("@"){QuickPanel(name:item.name,phone:phone)}
                else{ToolForm(name:item.name,defaults:item.args)}
            }.environmentObject(m).font(.google(14)).foregroundStyle(c.ink).tint(c.accent).background(c.bg).scrollIndicators(.never)
        }
        .alert(m.confirmation?.title ?? "Confirm",isPresented:Binding(get:{m.confirmation != nil},set:{if !$0{m.confirmation=nil}}),presenting:m.confirmation){request in
            Button("Cancel",role:.cancel){}
            Button("Continue"){m.run(request.work)}
        }message:{Text($0.message)}
        .alert("Pixel Flight Deck",isPresented:Binding(get:{!m.error.isEmpty},set:{if !$0{m.error=""}})){Button("OK"){m.error=""}}message:{Text(m.error)}
    }
    func bar(_ width:CGFloat)->some View{
        HStack(spacing:10){
            HStack(spacing:9){
                Artwork.image("robot").resizable().scaledToFit().frame(width:width>1000 ? 38:30)
                Text("Pixel Flight Deck").font(.google(width>1100 ? 25:width>850 ? 21:17,.semibold))
                    .tracking(-0.7).lineLimit(1).minimumScaleFactor(0.86).layoutPriority(1)
            }
            Spacer()
            HStack(spacing:3){
                ForEach(Page.allCases){page in
                    Button{
                        if m.page != page{m.page=page}
                    }label:{
                        HStack(spacing:8){
                            Image(systemName:page.symbol).font(.system(size:16,weight:.medium))
                            if width>1020 || m.page==page {Text(page.rawValue).font(.google(14,.semibold))}
                        }.lineLimit(1).padding(.horizontal,width>1120 ? 17:11).frame(height:40)
                        .foregroundStyle(m.page==page ? c["intense"]:c.sub)
                        .background{if m.page==page{Capsule().fill(c.tint).matchedGeometryEffect(id:"current",in:tabs)}}
                        .contentShape(Capsule())
                    }.buttonStyle(Feel()).help(page.rawValue).accessibilityLabel(page.rawValue)
                }
            }.padding(5).background(c.panel,in:Capsule())
             .animation(reduced ? nil:.smooth(duration:0.26),value:m.page)
            Spacer()
            HStack(spacing:5){
                Button{m.tool("@search")}label:{
                    HStack{Image(systemName:"magnifyingglass");if width>1175{Text("Search");Text("⌘ K").font(.google(12,.medium)).padding(4).background(c.soft,in:RoundedRectangle(cornerRadius:6))}}
                    .padding(.horizontal,13).frame(height:40).background(c.panel,in:Capsule())
                }.buttonStyle(.plain).help("Quick search")
                IconButton("paintpalette","Color palette"){m.tool("@palette")}
                IconButton(m.dark ? "sun.max":"moon","Switch theme"){m.dark.toggle()}
                IconButton("gearshape","Settings"){m.tool("@settings")}
            }.foregroundStyle(c.sub)
        }
    }
    var heading:some View{
        HStack{
            VStack(alignment:.leading,spacing:7){
                HStack(spacing:12){
                    Text(title).font(.google(36,.semibold)).tracking(-1.25)
                    if m.page == .device{
                        HStack(spacing:7){
                            Circle().fill(m.running ? c.green:c.sub).frame(width:8,height:8)
                            Text(m.running ? "Running":m.status["state"] as? String ?? "Connecting").font(.google(13,.medium))
                        }.padding(.horizontal,13).frame(height:30).foregroundStyle(m.running ? c.green:c.sub).background(m.running ? c["mint"]:c.soft,in:Capsule())
                    }
                }
                if m.page == .device {
                    HStack(spacing:8){
                        Button{NSPasteboard.general.clearContents();NSPasteboard.general.setString(m.machine["id"] as? String ?? "",forType:.string);m.toast("Device ID copied")}label:{
                            HStack{Text(m.machine["name"] as? String ?? "Android");Image(systemName:"doc.on.doc")}
                        }.buttonStyle(.plain).help("Copy device ID")
                        let detail=(m.status["renderer"] as? ObjectMap)?["detail"] as? String ?? "Android"
                        let ram=(m.machine["ram"] as? Int ?? 0)/1024
                        Text("·  \(detail)  ·  \(m.machine["cores"] as? Int ?? 0) vCPU  ·  \(ram) GB").lineLimit(1)
                    }.foregroundStyle(c.sub)
                }
            }
            Spacer()
            if m.page == .device{
                Button("Power",systemImage:"power"){m.tool("@power")}.pill()
                Button("Checkpoint",systemImage:"plus"){
                    let f=DateFormatter();f.dateFormat="yyyy-MM-dd HH-mm"
                    m.tool("checkpoint",["name":"Snapshot "+f.string(from:Date())])
                }.pill(true)
            }
            if m.page == .apps{Button("System status",systemImage:"chart.bar"){m.tool("@status")}.pill();Button("Mac windows",systemImage:"macwindow.on.rectangle"){m.tool("@windows")}.pill()}
            if m.page == .tools{Button("Recent activity",systemImage:"clock"){m.tool("@recent")}.pill()}
        }
    }
    var title:String{
        switch m.page{
        case .device:return (m.status["androidVersion"] as? String)?.components(separatedBy:" (").first ?? "Android"
        case .apps:return "Applications"
        case .tools:return "Tool library"
        default:return m.page.rawValue
        }
    }
}
