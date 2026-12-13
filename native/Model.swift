import SwiftUI
import UniformTypeIdentifiers

typealias ObjectMap = [String:Any]
enum Page:String,CaseIterable,Identifiable {
    case device="Device",apps="Apps",recovery="Recovery",network="Network",tools="Tools"
    var id:String {rawValue}
    var symbol:String {switch self {case .device:"iphone";case .apps:"square.grid.2x2";case .recovery:"square.3.layers.3d";case .network:"wifi";case .tools:"terminal"}}
}
struct OverlayItem:Identifiable {
    let id=UUID()
    let name:String
    var args:ObjectMap=[:]
}
struct ActionRequest:Identifiable {
    let id=UUID()
    let title:String
    let message:String
    let work:@MainActor () async throws -> Void
}
struct LocalError:LocalizedError {
    let detail:String
    init(_ s:String){detail=s}
    var errorDescription:String? {detail}
}
enum Local {
    static let base="http://127.0.0.1:8498"
    static let support=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Avo Control")
    static func request(_ path:String,_ args:ObjectMap=[:],file:URL?=nil) async throws -> Data {
        var req=URLRequest(url:URL(string:base+"/"+path)!)
        let key=try String(contentsOf:support.appendingPathComponent("dashboard.key"),encoding:.utf8)
        req.httpMethod="POST";req.timeoutInterval=path=="machine" ? 10:315
        req.setValue(base,forHTTPHeaderField:"Origin")
        req.setValue("Bearer "+key,forHTTPHeaderField:"Authorization")
        let response:(Data,URLResponse)
        if let file {
            var allowed=CharacterSet.alphanumerics;allowed.insert(charactersIn:"._-")
            req.setValue(file.lastPathComponent.addingPercentEncoding(withAllowedCharacters:allowed),forHTTPHeaderField:"X-File")
            response=try await URLSession.shared.upload(for:req,fromFile:file)
        }else{
            req.setValue("application/json",forHTTPHeaderField:"Content-Type")
            req.httpBody=try JSONSerialization.data(withJSONObject:args)
            response=try await URLSession.shared.data(for:req)
        }
        guard (response.1 as? HTTPURLResponse)?.statusCode==200 else{
            let error=(try? JSONSerialization.jsonObject(with:response.0)) as? ObjectMap
            throw LocalError(error?["error"] as? String ?? "Pixel Flight Deck could not complete this request.")
        }
        return response.0
    }
    static func json(_ path:String,_ args:ObjectMap=[:]) async throws -> Any {
        try JSONSerialization.jsonObject(with:await request(path,args),options:.fragmentsAllowed)
    }
}

@MainActor final class Dashboard: ObservableObject {
    @Published var machine:ObjectMap=[:]
    @Published var tools:[ObjectMap]=[]
    @Published var page:Page = .device {didSet{phone.fullscreen=false;sync()}}
    @Published var display=0 {didSet{sync()}}
    @Published var sheet:OverlayItem?
    @Published var confirmation:ActionRequest?
    @Published var message=""
    @Published var error=""
    @Published var offline=""
    @Published var libraryRevision=0
    @Published var dark=UserDefaults.standard.bool(forKey:"dark"){didSet{UserDefaults.standard.set(dark,forKey:"dark");share("dark",dark)}}
    @Published var openPhone=UserDefaults.standard.bool(forKey:"openPhone"){didSet{UserDefaults.standard.set(openPhone,forKey:"openPhone")}}
    @Published var pattern=UserDefaults.standard.string(forKey:"wallpaper") ?? "Bloom" {didSet{UserDefaults.standard.set(pattern,forKey:"wallpaper");share("pattern",pattern)}}
    @Published var tone=UserDefaults.standard.string(forKey:"tone") ?? "mint"{didSet{UserDefaults.standard.set(tone,forKey:"tone");share("tone",tone)}}
    @Published var pins=UserDefaults.standard.stringArray(forKey:"pins") ?? [] {didSet{UserDefaults.standard.set(pins,forKey:"pins");share("pins",pins)}}
    @Published var stars=UserDefaults.standard.stringArray(forKey:"stars") ?? [] {didSet{UserDefaults.standard.set(stars,forKey:"stars");share("stars",stars)}}
    private var receiving=false
    private var writing:Task<Void,Never>?
    private var revision=0
    private func share(_ key:String,_ value:Any){
        guard !receiving else{return}
        #if !VERIFY
        revision+=1
        let ticket=revision,previous=writing
        writing=Task{
            await previous?.value
            do{_=try await Local.json("preferences",[key:value])}catch{toast("Could not sync appearance")}
            if revision==ticket{writing=nil}
        }
        #endif
    }
    private func receive(_ prefs:ObjectMap){
        receiving=true
        defer{receiving=false}
        if let v=prefs["pattern"] as? String,DeskPattern.choices.contains(v),v != pattern{pattern=v}
        if let v=prefs["tone"] as? String,ThemeCatalog.shared.tones.contains(v),v != tone{tone=v}
        if let v=prefs["dark"] as? Bool,v != dark{dark=v}
        if let v=prefs["pins"] as? [String],v != pins{pins=v}
        if let v=prefs["stars"] as? [String],v != stars{stars=v}
    }
    var colors:Palette {Palette(tone,dark)}
    var views:[ObjectMap]{machine["views"] as? [ObjectMap] ?? []}
    var apps:[[String]]{(machine["apps"] as? [[String]] ?? []).filter{$0.count>=2}}
    var status:ObjectMap {machine["s"] as? ObjectMap ?? [:]}
    var running:Bool {status["state"] as? String=="running"}
    var wifi:Bool {machine["wifi"] as? Bool ?? false}
    var root:Bool {(machine["root"] as? ObjectMap)?["magisk"] as? Bool ?? false}
    let phone=Phone()
    var reopenDashboard:(()->Void)?
    lazy var phoneWindow=PhoneWindow(self)
    @Published var detached=false {didSet{sync()}}
    var phoneVisible=true {didSet{sync()}}
    func toggleWindow(){
        if sheet?.name=="@palette"{sheet=nil;phone.game.blocked=false}
        if detached{phoneWindow.dock()}else{phoneWindow.show()}
    }
    func toggleControls(){
        if detached{phoneWindow.show()}else if page != .device{page = .device}
        phone.game.enabled.toggle()
    }
    private var noticeTask:Task<Void,Never>?
    private var releaseVideo:Task<Void,Never>?
    private var pendingRefresh:Task<Void,Never>?
    var visible=true {didSet{sync()}}
    func sync(){
        let available=views.contains{($0["display"] as? Int)==display}
        let streaming=detached ? phoneVisible && !NSApp.isHidden:visible
        let pkg=views.first{$0["display"] as? Int==display}?["package"] as? String
        phone.game.configure(pkg ?? "display-\(display)",phone.size)
        // Keep the decoder warm across quick switches. Input stops immediately.
        if !detached && visible && available && page != .device{
            phone.game.surface?.cancelInput()
            if releaseVideo==nil{
                releaseVideo=Task{[weak self] in
                    do{try await Task.sleep(for:.seconds(2))}catch{return}
                    guard let self,!self.detached,self.page != .device else{return}
                    self.phone.select(nil)
                }
            }
            return
        }
        releaseVideo?.cancel();releaseVideo=nil
        phone.select(streaming && available ? display:nil)
    }
    func refresh() async {
        if let pendingRefresh {await pendingRefresh.value;return}
        let t=Task { () -> Void in
            do {
                let ticket=revision
                guard let m=try await Local.json("machine") as? ObjectMap else{throw LocalError("Missing device status")}
                machine=m;offline=""
                if writing==nil,revision==ticket,let prefs=m["preferences"] as? ObjectMap{receive(prefs)}
                if !views.contains(where:{$0["display"] as? Int==display}),let next=views.first?["display"] as? Int{display=next}
                sync()
                if tools.isEmpty {tools=try await Local.json("tools") as? [ObjectMap] ?? []}
            }catch {offline="Waiting for Pixel Flight Deck…"}
        }
        pendingRefresh=t;await t.value;pendingRefresh=nil
    }
    func call(_ shortName:String,_ args:ObjectMap=[:]) async throws -> Any {
        try await Local.json("call",["name":"avo_"+shortName,"args":args])
    }
    func command(_ command:String,_ extras:ObjectMap=[:]) async throws {
        var args=extras;args["command"]=command;args["confirm"]=command
        _=try await Local.json("command",args)
    }
    func run(_ work:@escaping @MainActor () async throws -> Void){
        Task {do {try await work();await refresh()}catch {self.error=error.localizedDescription}}
    }
    func toast(_ msg:String){
        noticeTask?.cancel();message=msg
        noticeTask=Task{try? await Task.sleep(for:.seconds(3));if !Task.isCancelled{message=""}}
    }
    func tool(_ shortName:String,_ defaults:ObjectMap=[:]){sheet=OverlayItem(name:shortName,args:defaults)}
    func launch(_ pkg:String){
        run { [self] in
            var target=views.first{$0["package"] as? String==pkg}
            if target == nil {
                _=try await call("launch",["package":pkg,"display":0])
                target=try await call("wait_app",["package":pkg,"timeout":10000]) as? ObjectMap
            }
            await refresh()
            display=target?["display"] as? Int ?? 0;page = .device
            if phone.paused{phone.pause()}
            if display==0 {
                try await Task.sleep(for:.seconds(1))
                await refresh()
                if display==0 && page == .device,let d=views.first(where:{$0["package"] as? String==pkg})?["display"] as? Int {display=d}
            }
        }
    }
    func upload(){
        let pick=NSOpenPanel();pick.allowsMultipleSelection=false
        pick.allowedContentTypes=[UTType(filenameExtension:"apk") ?? .data]
        pick.prompt="Add to library"
        guard pick.runModal() == .OK,let file=pick.url else{return}
        run { [self] in
            _=try await Local.request("upload",file:file)
            libraryRevision+=1;page = .apps;toast("APK added to library")
        }
    }
    func capture(){
        guard let image=phone.capture(),let data=image.tiffRepresentation,let bitmap=NSBitmapImageRep(data:data),let png=bitmap.representation(using:.png,properties:[:]) else{toast("Wait for the first frame");return}
        let dialog=NSSavePanel();dialog.allowedContentTypes=[.png];dialog.nameFieldStringValue="Pixel Flight Deck-\(Int(Date().timeIntervalSince1970)).png"
        if dialog.runModal() == .OK,let url=dialog.url{do{try png.write(to:url,options:.atomic);toast("Screenshot saved")}catch{self.error=error.localizedDescription}}
    }
    func rotate(_ angle:String){
        let d=display
        run { [self] in _=try await call("rotate",["display":d,"mode":angle]);toast(angle=="auto" ? "Auto-rotate on":"Rotated to \(angle)°") }
    }
    func toggleRoot(){
        guard machine["root"] is ObjectMap else{tool("root_status");return}
        let operation=root ? "root off":"root on"
        confirmation=ActionRequest(title:"Turn \(operation)?",message:"Changing Magisk restarts Android. Save open work first. The debug shell can still run as root with Magisk off."){[self] in try await command(operation)}
    }
    func toggleWifi(){
        let enable = !wifi
        confirmation=ActionRequest(title:enable ? "Turn Wi-Fi on?":"Turn Wi-Fi off?",message:enable ? "Reconnect Android to Wi-Fi.":"Active downloads and connections may stop."){ [self] in _=try await call("set_wifi",["value":enable])}
    }
}
