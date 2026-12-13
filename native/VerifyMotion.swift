#if VERIFY
import SwiftUI
import QuartzCore
@MainActor private final class Pacing:NSObject {
    private var gaps=[Double]()
    private var last=0.0
    @objc func tick(_ sender:CADisplayLink){
        let now=CACurrentMediaTime()
        if last>0{gaps.append((now-last)*1000)}
        last=now
    }
    func report(_ phase:String){
        let sorted=gaps.sorted()
        guard sorted.count>5 else{print("No samples for "+phase);return}
        let median=sorted[sorted.count/2],p95=sorted[sorted.count*95/100]
        print(String(format:"%@   %d ticks   median %.2f ms   p95 %.2f ms   max %.2f ms   >33.4 ms %d",phase,sorted.count,median,p95,sorted.last!,sorted.filter{$0>33.4}.count))
        fflush(stdout);gaps=[];last=0
    }
}
@MainActor func verifyMotion(_ model:Dashboard,_ root:NSView) async{
    let saved=(model.tone,model.pattern)
    let probe=Pacing()
    let link=root.displayLink(target:probe,selector:#selector(Pacing.tick))
    link.add(to:.main,forMode:.common)
    func settle() async {try? await Task.sleep(for:.milliseconds(450))}
    model.tool("@palette");await settle();probe.report("Open")
    for tone in ThemeCatalog.shared.tones{model.tone=tone;await settle()}
    probe.report("Tones")
    for pattern in DeskPattern.choices{model.pattern=pattern;await settle()}
    probe.report("Patterns")
    (model.tone,model.pattern)=saved
    model.sheet=nil;await settle();probe.report("Close")
    for _ in 0..<4{model.phone.fullscreen.toggle();await settle()}
    probe.report("Focus")
    for p in [Page.apps,.device,.apps,.device,.tools,.device]{
        model.page=p
        await settle()
    }
    probe.report("Tabs")
    let warm=model.phone.capture() != nil
    print("Warm return",warm,model.phone.status,model.phone.game.surface?.window != nil);fflush(stdout)
    model.page = .apps
    try? await Task.sleep(for:.milliseconds(2350))
    let stopped=model.phone.status=="No display"
    print("Idle stream stopped",stopped,model.phone.status,"cached pixel buffer",model.phone.capture() != nil);fflush(stdout)
    model.page = .device
    for _ in 0..<100 {
        if model.phone.status.hasPrefix("Live") && model.phone.capture() != nil{break}
        try? await Task.sleep(for:.milliseconds(100))
    }
    let live=model.phone.status.hasPrefix("Live") && model.phone.capture() != nil
    print("Reconnected",live,model.phone.status);fflush(stdout)
    guard warm && stopped && live else{exit(2)}
    link.invalidate()
}
#endif
