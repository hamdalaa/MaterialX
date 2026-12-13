import SwiftUI
import AVFoundation
import CoreImage

private extension Data {
    mutating func put<T: FixedWidthInteger>(_ x: T) {
        var n=x.bigEndian
        Swift.withUnsafeBytes(of:&n){append(contentsOf:$0)}
    }
    func units() -> [Data] {
        withUnsafeBytes { (p:UnsafeRawBufferPointer) -> [Data] in
            var parts=[Data](), start=0, i=0
            while i+2<p.count {
                if p[i]==0 && p[i+1]==0 && p[i+2]==1 {
                    let end=(i>start && p[i-1]==0) ? i-1:i
                    if end>start {parts.append(Data(p[start..<end]))}
                    i+=3;start=i
                } else {i+=1}
            }
            if start<p.count {parts.append(Data(p[start...]))}
            return parts
        }
    }
}

// One continuous decoder queue. Frames are enqueued directly on Apple's renderer.
private final class Decoder: @unchecked Sendable {
    let renderer: AVSampleBufferVideoRenderer
    var format: CMVideoFormatDescription?
    var onSize:(CGSize)->Void
    init(_ output:AVSampleBufferVideoRenderer, onSize:@escaping (CGSize)->Void){
        renderer=output;self.onSize=onSize
    }
    func accept(_ packet:Data, flags:UInt8, time:Int64) -> Bool {
        let units=packet.units()
        if flags&128 != 0 {
            guard let sps=units.first(where:{$0.first.map{$0&31==7} ?? false}),
                  let pps=units.first(where:{$0.first.map{$0&31==8} ?? false}) else{return false}
            let result=sps.withUnsafeBytes { a in pps.withUnsafeBytes { b in
                CMVideoFormatDescriptionCreateFromH264ParameterSets(allocator:nil,parameterSetCount:2,
                    parameterSetPointers:[a.baseAddress!.assumingMemoryBound(to:UInt8.self),b.baseAddress!.assumingMemoryBound(to:UInt8.self)],
                    parameterSetSizes:[a.count,b.count],nalUnitHeaderLength:4,formatDescriptionOut:&format)
            }}
            guard result==0, let format else{return false}
            renderer.flush()
            let dims=CMVideoFormatDescriptionGetDimensions(format)
            onSize(CGSize(width:Int(dims.width),height:Int(dims.height)))
            return true
        }
        guard let format,renderer.status != .failed else{return false}
        var bytes=Data(capacity:packet.count+16)
        for unit in units {bytes.put(UInt32(unit.count));bytes.append(unit)}
        var block:CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator:nil,memoryBlock:nil,blockLength:bytes.count,blockAllocator:kCFAllocatorDefault,customBlockSource:nil,offsetToData:0,dataLength:bytes.count,flags:0,blockBufferOut:&block)==0,let block else{return false}
        let status=bytes.withUnsafeBytes{ CMBlockBufferReplaceDataBytes(with:$0.baseAddress!,blockBuffer:block,offsetIntoDestination:0,dataLength:$0.count)}
        var t=CMSampleTimingInfo(duration:.invalid,presentationTimeStamp:CMTime(value:time,timescale:1000000),decodeTimeStamp:.invalid)
        var sample:CMSampleBuffer?
        guard status==0,CMSampleBufferCreateReady(allocator:nil,dataBuffer:block,formatDescription:format,sampleCount:1,sampleTimingEntryCount:1,sampleTimingArray:&t,sampleSizeEntryCount:1,sampleSizeArray:[bytes.count],sampleBufferOut:&sample)==0,let sample else{return false}
        if let a=CMSampleBufferGetSampleAttachmentsArray(sample,createIfNecessary:true) {
            let dict=unsafeBitCast(CFArrayGetValueAtIndex(a,0),to:CFMutableDictionary.self)
            CFDictionarySetValue(dict,Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        renderer.enqueue(sample)
        return true
    }
    func read(_ file:FileHandle){
        var buf=Data()
        while true {
            let data=file.availableData
            if data.isEmpty{return}
            buf.append(data)
            while buf.count>=12 {
                let i=buf.startIndex
                let n=buf[i+8..<i+12].reduce(0){$0*256+Int($1)}
                guard n>0,n<=16777216 else{return}
                if buf.count<12+n {break}
                let time=buf[i..<i+8].reduce(Int64(0)){($0<<8)|Int64($1)} & 0x3fffffffffffffff
                if !accept(buf.subdata(in:i+12..<i+12+n),flags:buf[i],time:time){return}
                buf.removeFirst(n+12)
            }
        }
    }
}

@MainActor final class Phone:ObservableObject {
    let game=GameControls()
    let video=AVSampleBufferDisplayLayer()
    @Published var size=CGSize(width:824,height:1784)
    @Published var status="Connecting…"
    @Published var paused=false
    @Published var fullscreen=false
    @Published var compact=UserDefaults.standard.bool(forKey:"compact") {didSet {UserDefaults.standard.set(compact,forKey:"compact");restart()}}
    var onTap:((String)->Void)?
    private var selected:Int?
    private var id=UUID()
    private var input:FileHandle?
    private var helper:Process?
    private let sink=DispatchQueue(label:"Avo.touch",qos:.userInteractive)
    private let videoQueue=DispatchQueue(label:"Avo.video",qos:.userInteractive)
    private var ready=false
    private var retry:Task<Void,Never>?
    init(){
        game.output={ [weak self] action,point,id in self?.touch(action,point,pointer:id) }
        game.observeControllers()
        video.videoGravity = .resizeAspect;video.backgroundColor=NSColor.black.cgColor}
    func stop(){
        game.surface?.cancelInput();game.release()
        id=UUID();retry?.cancel();retry=nil;ready=false
        if let file=input {sink.async {try? file.close()}}
        input=nil
        if let running=helper{
            // Prefer EOF so the bridge can clean up its Android session.
            DispatchQueue.global().asyncAfter(deadline:.now()+3){
                if running.isRunning{running.terminate()}
            }
            helper=nil
        }
        if !paused {video.sampleBufferRenderer.flush(removingDisplayedImage:true,completionHandler:nil)}
    }
    func select(_ display:Int?){
        if selected==display{return}
        selected=display;paused=false;restart()
    }
    func pause(){paused.toggle();restart()}
    func restart(){
        stop()
        guard !paused,let selected else{status=paused ? "Preview paused":"No display";return}
        status="Connecting…"
        let task=Process(), command=Pipe(), data=Pipe(), token=id
        let node=FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Avo Control/runtime/node").path
        guard FileManager.default.isExecutableFile(atPath:node) else {
            status="Run npm run setup to install video support"
            return
        }
        task.executableURL=URL(fileURLWithPath:node)
        task.arguments=[Bundle.main.resourceURL!.appendingPathComponent("native/bridge.mjs").path,String(selected),compact ? "compact":"full"]
        task.standardInput=command;task.standardOutput=data;task.standardError=FileHandle.nullDevice
        do{try task.run()}catch{status="Unable to start video";return}
        helper=task
        input=command.fileHandleForWriting
        let decoder=Decoder(video.sampleBufferRenderer){ [weak self] value in
            DispatchQueue.main.async {
                guard let self,self.id==token else{return}
                if self.size != value{self.game.surface?.cancelInput();self.game.configure(self.game.package,value)}
                self.size=value;self.status="Live  ·  \(Int(value.width)) × \(Int(value.height))";self.ready=true
            }
        }
        videoQueue.async { [weak self] in
            decoder.read(data.fileHandleForReading)
            try? data.fileHandleForReading.close()
            DispatchQueue.main.async {
                guard let self,self.id==token else{return}
                self.ready=false;self.status="Reconnecting…"
                self.retry=Task{try? await Task.sleep(for:.seconds(1));if self.id==token {self.restart()}}
            }
        }
        retry=Task{ [weak self] in
            try? await Task.sleep(for:.seconds(10))
            guard let self,self.id==token,!self.ready else{return}
            self.restart()
        }
    }
    func send(_ bytes:Data){
        guard let input,ready else{return}
        sink.async {try? input.write(contentsOf:bytes)}
    }
    private func position(_ p:CGPoint)->Data {
        var b=Data()
        b.put(UInt32(max(0,min(size.width-1,p.x*size.width))))
        b.put(UInt32(max(0,min(size.height-1,p.y*size.height))))
        b.put(UInt16(size.width));b.put(UInt16(size.height))
        return b
    }
    func touch(_ action:UInt8,_ p:CGPoint,pointer:UInt64=UInt64.max-1){
        var b=Data([2,action]);b.put(pointer);b+=position(p)
        b.put(UInt16(action==1 || action==3 ? 0:65535));b.put(UInt64(0));send(b)
    }
    func wheel(_ p:CGPoint,_ x:CGFloat,_ y:CGFloat){
        var b=Data([3])+position(p)
        for delta in [x,y]{b.put(Int16(clamping:Int(delta*2048)))}
        b.put(UInt32(0));send(b)
    }
    func key(_ code:UInt32){
        var b=Data()
        for action:UInt8 in [0,1]{b.append(0);b.append(action);b.put(code);b.put(UInt64(0))}
        send(b)
    }
    func text(_ value:String){
        let bytes=Data(value.utf8)
        guard !bytes.isEmpty,bytes.count<=300 else{return}
        var b=Data([1]);b.put(UInt32(bytes.count));b+=bytes;send(b)
    }
    func capture() -> NSImage? {
        guard let pixels=video.sampleBufferRenderer.displayedPixelBuffer() else{return nil}
        let image=CIImage(cvPixelBuffer:pixels)
        guard let cg=CIContext().createCGImage(image,from:image.extent) else{return nil}
        return NSImage(cgImage:cg,size:.zero)
    }
}

final class TouchSurface:NSView {
    weak var phone:Phone?
    override var isFlipped:Bool{true}
    override var acceptsFirstResponder:Bool{true}
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool {true}
    override func layout(){
        super.layout()
        CATransaction.begin();CATransaction.setDisableActions(true)
        if phone?.video.superlayer === layer{phone?.video.frame=bounds};CATransaction.commit()
    }
    func point(_ e:NSEvent)->CGPoint{
        let p=convert(e.locationInWindow,from:nil)
        return CGPoint(x:p.x/max(1,bounds.width),y:p.y/max(1,bounds.height))
    }
    private var down:CGPoint?
    override func mouseDown(with e:NSEvent){window?.makeFirstResponder(self);down=point(e);phone?.touch(0,point(e))}
    override func mouseDragged(with e:NSEvent){guard down != nil else{return};down=point(e);phone?.touch(2,point(e))}
    override func mouseUp(with e:NSEvent){if down != nil{phone?.touch(1,point(e));down=nil}}
    func cancelInput(){
        if let down{phone?.touch(1,down);self.down=nil}
        if phone?.game.surface === self{phone?.game.release()}
    }
    override func resignFirstResponder()->Bool{cancelInput();return super.resignFirstResponder()}
    override func viewDidMoveToWindow(){
        super.viewDidMoveToWindow()
        for n in [NSWindow.didResignKeyNotification,NSWindow.didBecomeKeyNotification,NSApplication.didResignActiveNotification]{
            NotificationCenter.default.removeObserver(self,name:n,object:nil)
        }
        guard let window else{cancelInput();return}
        NotificationCenter.default.addObserver(self,selector:#selector(blur),name:NSWindow.didResignKeyNotification,object:window)
        NotificationCenter.default.addObserver(self,selector:#selector(focusGame),name:NSWindow.didBecomeKeyNotification,object:window)
        NotificationCenter.default.addObserver(self,selector:#selector(blur),name:NSApplication.didResignActiveNotification,object:nil)
        focusGame()
    }
    @objc private func blur(_ note:Notification){cancelInput()}
    @objc private func focusGame(_ note:Notification?=nil){phone?.game.focus()}
    override func keyUp(with e:NSEvent){
        if phone?.game.key(e.keyCode,false) != true{super.keyUp(with:e)}
    }
    override func rightMouseDown(with e:NSEvent){phone?.key(4)}
    override func scrollWheel(with e:NSEvent){
        let k:CGFloat=e.hasPreciseScrollingDeltas ? 0.045:1
        phone?.wheel(point(e),e.scrollingDeltaX*k,e.scrollingDeltaY*k)
    }
    override func keyDown(with e:NSEvent){
        if phone?.game.blocked==true{super.keyDown(with:e);return}
        if e.modifierFlags.contains(.command){super.keyDown(with:e);return}
        if let game=phone?.game,game.enabled{
            if e.keyCode==53{game.enabled=false;return}
            if game.editing || game.key(e.keyCode,true){return}
        }
        if let code=([36:66,51:67,53:4,48:61,123:21,124:22,125:20,126:19] as [UInt16:UInt32])[e.keyCode]{phone?.key(code)}
        else if let text=e.characters,!text.isEmpty {phone?.text(text)}
    }
    @objc func paste(_ sender:Any?){if let t=NSPasteboard.general.string(forType:.string){phone?.text(t)}}
}
struct ScreenView:NSViewRepresentable {
    let phone:Phone
    func makeNSView(context:Context)->TouchSurface{
        let v=TouchSurface();v.wantsLayer=true;v.phone=phone
        phone.game.surface?.cancelInput()
        phone.game.surface=v
        phone.video.removeFromSuperlayer()
        v.layer?.addSublayer(phone.video);return v
    }
    func updateNSView(_ v:TouchSurface,context:Context){}
}
