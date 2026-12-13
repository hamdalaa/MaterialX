import SwiftUI
import AVFoundation

enum AvoCLI {
    static let app=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Avo.app")
    static func run(_ args:[String]) async throws ->String {
        try await Task.detached(priority:.userInitiated){
            let p=Process(),pipe=Pipe()
            p.executableURL=app.appendingPathComponent("Contents/MacOS/avoctl")
            p.arguments=args;p.standardOutput=pipe;p.standardError=pipe
            try p.run()
            let data=pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            let message=String(decoding:data,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
            if p.terminationStatus != 0 {throw LocalError(message.isEmpty ? "The emulator did not complete the operation.":String(message.prefix(650)))}
            return message
        }.value
    }
    static func json(_ args:[String]) async throws ->ObjectMap {
        let s=try await run(args)
        guard let j=try JSONSerialization.jsonObject(with:Data(s.utf8)) as? ObjectMap else{throw LocalError("Unexpected response from the emulator.")}
        return j
    }
    @MainActor static func open(_ pane:String) {
        let route=pane=="googleApps" ? "system":pane
        guard let url=URL(string:"avo-control-panel://"+route) else{return}
        NSWorkspace.shared.open([url],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration())
    }
}

@MainActor final class AvoSettings:ObservableObject {
    @Published var config:ObjectMap=[:]
    @Published var pending=[String:String]()
    @Published var info=""
    @Published var busy=false
    @Published var profiles=[String:String]()
    private func stored(_ path:String)->String {
        let raw=path.split(separator:".").reduce(config as Any?){($0 as? ObjectMap)?[String($1)]}
        if let number=raw as? NSNumber,CFGetTypeID(number)==CFBooleanGetTypeID(){return number.boolValue ? "true":"false"}
        return raw.map{String(describing:$0)} ?? ""
    }
    func value(_ path:String)->String{pending[path] ?? stored(path)}
    func set(_ path:String,_ value:String){
        pending[path]=value==stored(path) ? nil:value
        info=""
    }
    func reload() async {
        do{
            config=try await AvoCLI.json(["config"])
            if profiles.isEmpty{
                let url=AvoCLI.app.appendingPathComponent("Contents/Resources/profiles/devices")
                var options=[String:String]()
                for item in (try? FileManager.default.contentsOfDirectory(at:url,includingPropertiesForKeys:nil)) ?? [] where item.pathExtension=="json"{
                    guard let d=try? Data(contentsOf:item),let doc=try? JSONSerialization.jsonObject(with:d) as? ObjectMap,let id=doc["id"] as? String,let title=doc["name"] as? String else{continue}
                    options[id]=title
                }
                profiles=options
            }
        }catch{info=error.localizedDescription}
    }
    func apply() async {
        guard !busy,!pending.isEmpty else{return}
        busy=true;defer{busy=false}
        do{
            let values=pending
            for path in ["defaultWindowSize.width","defaultWindowSize.height"] where values[path] != nil {
                guard let n=Int(value(path)),n>=240 else{throw LocalError("Enter whole window dimensions of at least 240 points.")}
            }
            let old=values.keys.filter{stored($0).isEmpty}
            guard old.isEmpty else {throw LocalError("Unavailable in the installed engine: "+old.joined(separator:", "))}
            let args=values.keys.sorted().map{$0+"="+values[$0]!}
            _=try await AvoCLI.run(["config"]+args)
            config=try await AvoCLI.json(["config"])
            for (path,value) in values where stored(path)==value {pending[path]=nil}
            info=pending.isEmpty ? "Saved and verified. Restart Android for hardware changes.":"The emulator did not apply every change. Review the remaining settings."
        }catch{info=error.localizedDescription}
    }
}

struct AvoPreferences:View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var selection
    @EnvironmentObject var m:Dashboard
    @Environment(\.dismiss) var dismiss
    @StateObject var s=AvoSettings()
    @State var section="general"
    @State private var search=""
    @State private var confirm=false
    @State private var discard=false
    @State private var action:ActionRequest?
    @AppStorage("AvoRecordAndroidSound",store:UserDefaults(suiteName:"com.avodroid.WindowHost")) var sound=true
    @AppStorage("AvoAskBeforeQuittingGames",store:UserDefaults(suiteName:"com.avodroid.WindowHost")) var ask=true
    @AppStorage("AvoScrollModeDefault",store:UserDefaults(suiteName:"com.avodroid.WindowHost")) var scroll="automatic"
    @AppStorage("AvoAppearance",store:UserDefaults(suiteName:"com.avodroid.WindowHost")) var appearance="system"
    let panes=[
      ["general","General","gearshape","appearance dock aliases shortcuts translation notifications game"],
      ["android","Android","iphone","version checkpoints maintenance update reset"],
      ["googleApps","Google Apps","play","play store gapps microg"],
      ["performance","Performance","gauge.with.dots.needle.50percent","memory cpu pause ram cores"],
      ["storage","Storage","internaldrive","disk space move location folder"],
      ["graphics","Graphics","display","renderer fps gpu resolution scaling orientation metalfx game cache window hud"],
      ["devices","Devices","antenna.radiowaves.left.and.right","wifi wi-fi network mobile bluetooth camera microphone volume location mouse clipboard sharing sound"],
      ["privacy","Privacy & Security","hand.raised","identity hardware profile device"],
      ["fingerprints","Fingerprints","touchid","sensor touch"],
      ["developer","Developer","terminal","adb root debug port"],
      ["about","About","info.circle","version updates"],
      ["desk","Pixel Flight Deck","paintpalette","theme palette color video wallpaper game controls"]
    ]
    var c:Palette{m.colors}
    var body:some View {
        HStack(spacing:0){
            VStack(alignment:.leading,spacing:12){
                Text("Settings").font(.google(24,.semibold)).padding(.horizontal,10)
                TextField("Find a setting",text:$search).textFieldStyle(.plain).padding(11).background(c.panel,in:Capsule())
                ScrollView{
                    VStack(alignment:.leading,spacing:3){
                        ForEach(panes.filter{search.isEmpty || $0.joined(separator:" ").localizedCaseInsensitiveContains(search)},id:\.self){item in
                            Button{section=item[0]}label:{
                                HStack(spacing:9){Image(systemName:item[2]).frame(width:21);Text(item[1]).font(.google(14,.medium));Spacer()}
                                    .padding(.horizontal,11).frame(height:38).background{if section==item[0]{Capsule().fill(c.tint).matchedGeometryEffect(id:"section",in:selection)}}.contentShape(Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.padding(16).frame(width:226).background(c.soft)
             .animation(reduced ? nil:.smooth(duration:0.25),value:section)
            VStack(spacing:14){
                HStack{
                    Text(panes.first{$0[0]==section}?[1] ?? "").font(.google(24,.semibold))
                    Spacer()
                    if section != "desk" {Button("Advanced settings ↗"){AvoCLI.open(section)}.buttonStyle(.plain).foregroundStyle(c.accent)}
                    IconButton("arrow.clockwise","Reload values"){Task{await s.reload()}}
                }
                ZStack(alignment:.top){
                    ScrollView{
                        VStack(alignment:.leading,spacing:15){
                            if s.config.isEmpty && s.info.isEmpty{ProgressView().frame(maxWidth:.infinity)}
                            else{detail}
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,2)
                    }.id(section).disabled(s.busy).transition(.opacity)
                }.animation(reduced ? nil:.easeOut(duration:0.18),value:section)
                Divider()
                HStack{
                    if !s.info.isEmpty{Text(s.info).font(.google(12)).foregroundStyle(c.sub).lineLimit(4).textSelection(.enabled)}
                    Spacer()
                    if !s.pending.isEmpty{
                        Button("Revert"){s.pending.removeAll();s.info=""}.pill()
                        Button("Apply (\(s.pending.count))"){confirm=true}.pill(true)
                    }
                    Button("Done"){if !s.pending.isEmpty{discard=true}else{dismiss()}}.pill(s.pending.isEmpty).keyboardShortcut(.cancelAction)
                }.disabled(s.busy)
            }.padding(21).frame(maxWidth:.infinity)
        }.frame(width:min(1000,(NSScreen.main?.visibleFrame.width ?? 1140)-90),height:min(716,(NSScreen.main?.visibleFrame.height ?? 890)-105))
        .environmentObject(s).interactiveDismissDisabled(!s.pending.isEmpty || s.busy).scrollIndicators(.never)
        .task{await s.reload()}
        .alert("Apply emulator settings?",isPresented:$confirm){
            Button("Cancel",role:.cancel){}
            Button("Apply"){Task{await s.apply();await m.refresh()}}
        }message:{Text(s.pending.keys.sorted().map{"\($0) → \(s.value($0))"}.joined(separator:"\n")+"\n\nHardware changes may require a restart. Device sharing can grant Android access to Mac resources.")}
        .alert("Discard pending changes?",isPresented:$discard){Button("Cancel",role:.cancel){};Button("Discard",role:.destructive){dismiss()}}
        .alert(action?.title ?? "Confirm",isPresented:Binding(get:{action != nil},set:{if !$0{action=nil}}),presenting:action){item in
            Button("Cancel",role:.cancel){}
            Button("Continue"){Task{do{try await item.work();await s.reload();await m.refresh()}catch{s.info=error.localizedDescription}}}
        }message:{Text($0.message)}
    }
    @ViewBuilder var detail:some View{
        switch section{
        case "general":general
        case "graphics":GraphicsPane()
        case "devices":devices
        case "performance":performance
        case "privacy":
            VStack(alignment:.leading,spacing:15){
                Picker("Device profile",selection:bind("deviceProfileID")){
                    ForEach(s.profiles.keys.sorted(),id:\.self){key in Text(s.profiles[key] ?? key).tag(key)}
                }
                flag("Emulate hardware","emulateHardware")
                Text("Hardware changes take effect after restarting Android.").foregroundStyle(c.sub)
            }.panel()
        case "developer":developer
        case "desk":
            DeskPreferences(phone:m.phone,game:m.phone.game)
        default:MaintenancePane(section:section)
        }
    }
    func bind(_ path:String)->Binding<String>{Binding(get:{s.value(path)},set:{s.set(path,$0)})}
    func flag(_ title:String,_ path:String)->some View{
        HStack{Text(title);Spacer();Toggle(title,isOn:Binding(get:{s.value(path)=="true"},set:{s.set(path,String($0))})).labelsHidden().toggleStyle(.switch)}
    }
    func choice(_ title:String,_ path:String,_ values:[String])->some View{
        HStack{Text(title);Spacer();Picker(title,selection:bind(path)){ForEach(values,id:\.self){v in Text(v).tag(v)}}.labelsHidden().frame(width:135)}
    }
    var general:some View{
        VStack(alignment:.leading,spacing:15){
            VStack(alignment:.leading,spacing:14){
                Text("Window preferences apply immediately.").foregroundStyle(c.sub)
                Picker("Android windows",selection:$appearance){Text("System").tag("system");Text("Light").tag("light");Text("Dark").tag("dark")}
                    .pickerStyle(.segmented).onChange(of:appearance){_,v in
                        DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.avodroid.appearanceChanged"),object:nil,userInfo:["AvoAppearance":v],deliverImmediately:true)
                    }
                Toggle("Ask before quitting games",isOn:$ask)
                Toggle("Include Android sound in app recordings",isOn:$sound)
                Button("Customize Pixel Flight Deck"){section="desk"}.pill()
            }.panel()
            VStack(alignment:.leading,spacing:13){
                Text("Shortcuts and notifications").font(.headline)
                flag("Create Desktop aliases","createDesktopAlias")
                flag("Add new apps to the Dock","addToDock")
                flag("Dock badges","dockBadges")
                flag("Prepare screen translation at startup","translationAtStartup")
                TranslationChoice()
                Button("Recreate app shortcuts"){
                    action=ActionRequest(title:"Recreate shortcuts?",message:"Refresh Mac shortcuts and icons for all Android apps."){_=try await AvoCLI.run(["shortcuts"]);s.info="Shortcuts updated"}
                }.pill()
                Button("Notification permissions ↗"){AvoCLI.open("general")}.buttonStyle(.plain).foregroundStyle(c.accent)
            }.panel()
        }
    }
    var performance:some View{
        VStack(alignment:.leading,spacing:16){
            let maxMem=min(16384,Int(ProcessInfo.processInfo.physicalMemory/2097152))
            Picker("Memory",selection:bind("memoryMiB")){
                ForEach(Array(stride(from:2048,through:maxMem,by:512)),id:\.self){n in Text("\(Double(n)/1024,specifier:"%g") GB").tag(String(n))}
            }
            choice("Virtual processors","cpuCount",(1...ProcessInfo.processInfo.processorCount).map(String.init))
            flag("Reclaim unused memory while idle","balloonWhenIdle")
            Picker("Pause when idle",selection:bind("autoPauseMinutes")){
                Text("Never").tag("0")
                ForEach([5,15,30],id:\.self){n in Text("\(n) minutes").tag(String(n))}
            }
            Text("Memory and CPU changes require restarting Android. Frame rate and renderer options are under Graphics.").foregroundStyle(c.sub)
            HStack{
                Button("Graphics"){section="graphics"}.pill()
                Button("Retry GPU…"){
                    action=ActionRequest(title:"Retry GPU rendering?",message:"Android will restart. Save any open work first."){_=try await AvoCLI.run(["retry-gpu"])}
                }.pill()
            }
        }.panel()
    }
    var developer:some View{
        VStack(alignment:.leading,spacing:15){
            flag("ADB support","adbEnabled")
            HStack{Text("Local ADB port");Spacer();Text(s.value("adbPort")).textSelection(.enabled);if s.value("adbPort") != "5867"{Button("Restore 5867"){s.set("adbPort","5867")}.pill()}}
            Text("Pixel Flight Deck uses 127.0.0.1:5867. Turning off ADB disconnects video, input and Android tools. You can turn it back on here.").foregroundStyle(c.sub)
            Divider()
            Label(m.root ? "Magisk is on":"Magisk is off",systemImage:"checkmark.shield")
            Button(m.root ? "Turn root off…":"Turn root on…"){
                let op=m.root ? "root off":"root on"
                action=ActionRequest(title:"Turn \(op)?",message:"Android will restart. Save any open work first. The debug shell can still run as root with Magisk off."){try await m.command(op)}
            }.pill()
            flag("Base VM root","rooted")
            Text("The underlying debug shell and Magisk are separate. Base VM root changes take effect when Android restarts.").foregroundStyle(c.sub)
        }.panel()
    }
    var devices:some View{
        VStack(alignment:.leading,spacing:15){
            VStack(alignment:.leading,spacing:13){
                Text("Connections").font(.headline)
                flag("Wi-Fi","wifiEnabled")
                choice("Network speed","networkSpeed",["full","nr","lte","hspa","umts","edge","gprs"])
                flag("Cellular","cellularEnabled")
                choice("Mobile network","mobileNetworkType",["gprs","edge","umts","hspa","lte","nr"])
                choice("Signal bars","cellularSignal",["0","1","2","3","4"])
                flag("Bluetooth","bluetoothEnabled")
                flag("Share Mac Bluetooth","shareMacBluetooth")
            }.panel()
            VStack(alignment:.leading,spacing:13){
                Text("Cameras and sound").font(.headline)
                flag("Cameras","camerasEnabled")
                camera("Back camera","backCamera");camera("Front camera","frontCamera")
                flag("Microphone","microphoneEnabled")
                HStack{Text("Media volume");Spacer();ForEach(["lower","raise"],id:\.self){direction in
                    Button(direction.capitalized){Task{do{_=try await m.call("adjust_volume",["direction":direction])}catch{s.info=error.localizedDescription}}}.pill()
                }}
            }.panel()
            VStack(alignment:.leading,spacing:14){
                Text("Sharing and input").font(.headline)
                flag("Share location","shareLocation")
                flag("Shared clipboard","shareClipboard")
                if s.config["sharedFolderPath"] != nil{
                    flag("Shared folder","shareFolder")
                    Text(s.value("sharedFolderPath")).lineLimit(2).textSelection(.enabled)
                    Button("Change folder…"){
                        let p=NSOpenPanel();p.canChooseDirectories=true;p.canChooseFiles=false
                        if p.runModal() == .OK,let url=p.url{s.set("sharedFolderPath",url.path);s.set("shareFolder","true")}
                    }.pill()
                }else{Button("Choose shared folder ↗"){AvoCLI.open("storage")}.pill()}
                Picker("Scroll in Android windows",selection:$scroll){Text("Automatic").tag("automatic");Text("Mouse wheel").tag("mouseWheel");Text("Swipe").tag("swipe")}
                Button("Choose a location ↗"){AvoCLI.open("devices")}.buttonStyle(.plain).foregroundStyle(c.accent)
            }.panel()
        }
    }
    func camera(_ title:String,_ key:String)->some View{
        let devices=AVCaptureDevice.DiscoverySession(deviceTypes:[.builtInWideAngleCamera,.external],mediaType:.video,position:.unspecified).devices
        return Picker(title,selection:bind(key)){
            Text("Emulated").tag("emulated");Text("None").tag("none")
            ForEach(devices,id:\.uniqueID){device in Text(device.localizedName).tag("mac:"+device.uniqueID)}
        }
    }
}
