#if VERIFY
import SwiftUI
import AVFoundation
@MainActor func verifyNative(_ model:Dashboard) async {
    let output=Bundle.main.bundleURL.deletingLastPathComponent()
    func report(_ text:String){print(text);fflush(stdout)}
    func wait(_ ms:Int) async {try? await Task.sleep(for:.milliseconds(ms))}
    func scrollers(_ root:NSView)->Int {
        var count=0
        if let s=root as? NSScrollView,s.hasVerticalScroller && s.verticalScroller?.isHidden==false{count+=1}
        return count+root.subviews.map{scrollers($0)}.reduce(0,+)
    }
    verifyGameMapping()
    await model.refresh()
    guard !model.views.isEmpty else{report("No display for live checks");exit(1)}
    guard let win=NSApp.windows.first(where:{$0.title=="Pixel Flight Deck"}),let root=win.contentView else{report("No window");exit(1)}
    for _ in 0..<90 {if model.phone.video.sampleBufferRenderer.displayedPixelBuffer() != nil{break}; await wait(100)}
    report("Video \(model.phone.status), image \(model.phone.capture() != nil), catalog \(model.tools.count)")
    await wait(400)
    func snapshot(_ name:String,_ root:NSView) {
        if let rep=root.bitmapImageRepForCachingDisplay(in:root.bounds){
            root.cacheDisplay(in:root.bounds,to:rep)
            try? rep.representation(using:.png,properties:[:])?.write(to:output.appendingPathComponent(name+".png"))
        }
    }
    if ProcessInfo.processInfo.environment["AVO_MOTION"]=="1"{
        win.setContentSize(NSSize(width:1300,height:930));await wait(550)
        await verifyMotion(model,root)
        await wait(1100);snapshot("stage-portrait",root)
        let savedSize=model.phone.size
        model.phone.size=CGSize(width:1784,height:824)
        await wait(650);snapshot("stage-wide",root)
        model.phone.size=savedSize
        win.setContentSize(NSSize(width:790,height:740))
        await wait(600);snapshot("stage-small",root)
        model.phone.stop();await wait(350);NSApp.terminate(nil);return
    }
    if ProcessInfo.processInfo.environment["AVO_THEMES"]=="1"{
        let catalog=ThemeCatalog.shared
        precondition(catalog.tones.count==12 && catalog.patterns.count==8)
        var images=0
        for dark in [false,true]{
            for tone in catalog.tones{
                let palette=Palette(tone,dark)
                precondition(Palette.colors[palette.name]?["accent"] != nil)
                for pattern in catalog.patterns where pattern != "Plain"{
                    let asset=(pattern=="Bloom" ? "":pattern)+palette.name
                    for prefix in ["","preview-"]{
                        precondition(Bundle.main.url(forResource:prefix+asset,withExtension:"png") != nil)
                        images+=1
                    }
                }
            }
        }
        let initial=(model.tone,model.dark,model.pattern)
        for dark in [true,false]{
            model.dark=dark;model.tone=dark ? "iris":"honey";model.pattern=dark ? "Bloom":"Peaks"
            model.tool("@palette");await wait(650)
            precondition(win.attachedSheet==nil && model.phone.game.blocked)
            snapshot(dark ? "themes-dark":"themes-light",root)
            model.sheet=nil;await wait(450)
        }
        (model.tone,model.dark,model.pattern)=initial
        model.tool("@settings",["section":"desk"]);await wait(1200)
        guard let pane=win.attachedSheet?.contentView else{fatalError("Settings missing")}
        snapshot("themes-settings",pane)
        report("Verified 12 palettes, 8 wallpapers, \(images) full-size and preview assets. Visible scrollers \(scrollers(pane))")
        model.sheet=nil;await wait(360)
        model.phone.stop();await wait(300);NSApp.terminate(nil);return
    }
    win.setContentSize(NSSize(width:1300,height:930));await wait(400)
    snapshot("mac-main",root)
    let desk=model.phone
    let layer=desk.video
    model.phoneWindow.show()
    await wait(600)
    guard let solo=model.phoneWindow.window,let scene=solo.contentView else{fatalError("Missing phone window")}
    precondition(layer.superlayer === desk.game.surface?.layer && desk.game.surface?.window === solo)
    let original=desk.game.output
    var packets=[UInt8]()
    desk.game.output={action,_,_ in packets.append(action)}
    desk.game.enabled=true
    await wait(240)
    precondition(solo.firstResponder === desk.game.surface)
    if let down=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:solo.windowNumber,context:nil,characters:"w",charactersIgnoringModifiers:"w",isARepeat:false,keyCode:13){
        solo.sendEvent(down)
    }
    precondition(packets==[0,2])
    report("Before blur active \(NSApp.isActive) solo \(solo.isKeyWindow) main \(win.isKeyWindow)")
    win.makeKeyAndOrderFront(nil)
    await wait(240)
    report("After blur active \(NSApp.isActive) solo \(solo.isKeyWindow) main \(win.isKeyWindow), events \(packets)")
    if !NSApp.isActive{NotificationCenter.default.post(name:NSWindow.didResignKeyNotification,object:solo)}
    precondition(packets==[0,2,1])
    solo.makeKeyAndOrderFront(nil)
    desk.game.output=original
    desk.game.editing=true
    solo.setContentSize(NSSize(width:336,height:650))
    await wait(380)
    snapshot("phone-edit",scene)
    let screen=desk.game.surface!.bounds
    precondition(abs(screen.width/screen.height-desk.size.width/desk.size.height)<0.01)
    desk.game.editing=false;desk.game.enabled=false
    model.page = .apps
    await wait(400)
    precondition(desk.game.surface?.window === solo && desk.capture() != nil)
    model.phoneWindow.dock()
    await wait(540)
    precondition(!model.detached && desk.game.surface?.window === win && layer.superlayer === desk.game.surface?.layer)
    report("Phone passed detach, input routing, window blur, resize, page change and docking")
    model.tool("@palette")
    await wait(500)
    precondition(win.attachedSheet==nil && desk.game.blocked)
    snapshot("palette",root)
    model.sheet=nil;await wait(480)
    precondition(!desk.game.blocked)
    if ProcessInfo.processInfo.environment["AVO_QUICK"]=="1"{desk.stop();NSApp.terminate(nil);return}
    if ProcessInfo.processInfo.environment["AVO_METRICS"] != nil{
        let renderer=model.phone.video.sampleBufferRenderer
        report("Starting metrics")
        for i in 0..<11{
            if let data=await renderer.videoPerformanceMetrics{report("t=\(i) total=\(data.totalNumberOfFrames) dropped=\(data.numberOfDroppedFrames) corrupt=\(data.numberOfCorruptedFrames)")}
            await wait(1000)
        }
    }
    if ProcessInfo.processInfo.environment["AVO_CHECK_TOUCH"]=="1",
       model.views.first(where:{$0["display"] as? Int == 0})?["package"] as? String=="com.android.launcher3",
       model.display==0,model.phone.size.height>model.phone.size.width {
        let ci=CIContext()
        func pixels()->[Int]{
            guard let p=model.phone.video.sampleBufferRenderer.displayedPixelBuffer() else{return []}
            let image=CIImage(cvPixelBuffer:p)
            let tiny=image.transformed(by:CGAffineTransform(scaleX:10/image.extent.width,y:10/image.extent.height))
            var bytes=[UInt8](repeating:0,count:400)
            ci.render(tiny,toBitmap:&bytes,rowBytes:40,bounds:CGRect(x:0,y:0,width:10,height:10),format:.RGBA8,colorSpace:CGColorSpaceCreateDeviceRGB())
            return bytes.map{Int($0)}
        }
        let home=pixels()
        func delta()->Int{zip(home,pixels()).reduce(0){$0+abs($1.0-$1.1)}}
        model.phone.touch(0,CGPoint(x:0.48,y:0.68),pointer:1)
        for i in 1...22{await wait(11);model.phone.touch(2,CGPoint(x:0.48,y:0.68-Double(i)*0.024),pointer:1)}
        model.phone.touch(1,CGPoint(x:0.48,y:0.152),pointer:1)
        await wait(850)
        let drawer=delta()
        model.phone.key(3);await wait(1050)
        let restored=delta()
        precondition(drawer>500 && restored<drawer/2)
        report("Touch and home frame difference \(drawer) -> \(restored)")
    }
    for p in Page.allCases{
        model.page=p
        await wait(500)
        report("\(p.rawValue) visible scrollers \(scrollers(root))")
    }
    let settings=AvoSettings()
    await settings.reload()
    report("Config keys \(settings.config.count), profiles \(settings.profiles.count)")
    let n=settings.value("cpuCount")
    settings.set("cpuCount",n=="2" ? "4":"2")
    precondition(settings.pending.count==1)
    settings.set("cpuCount",n)
    precondition(settings.pending.isEmpty)
    for key in ["general","performance","graphics","devices","developer","privacy","fingerprints","storage","android","googleApps","about","desk"]{
        model.tool("@settings",["section":key])
        await wait(780)
        if let panel=win.attachedSheet?.contentView{
            report("Pane \(key) scrollers \(scrollers(panel)), width \(Int(panel.bounds.width))")
            if let rep=panel.bitmapImageRepForCachingDisplay(in:panel.bounds){
                panel.cacheDisplay(in:panel.bounds,to:rep)
                try? rep.representation(using:.png,properties:[:])?.write(to:output.appendingPathComponent("settings-"+key+".png"))
            }
        }else{report("Missing sheet "+key)}
        model.sheet=nil;await wait(370)
    }
    for key in ["@status","@windows","@search","@performance","identity"]{
        model.tool(key)
        await wait(700)
        if let panel=win.attachedSheet?.contentView{
            report("Sheet \(key) scrollers \(scrollers(panel))")
        }else{report("Missing sheet "+key)}
        model.sheet=nil;await wait(420)
    }
    model.page = .device;win.setContentSize(NSSize(width:790,height:740));await wait(900);snapshot("mac-narrow",root)
    model.phone.stop();await wait(350);report("Verification complete")
    NSApp.terminate(nil)
}
#endif
