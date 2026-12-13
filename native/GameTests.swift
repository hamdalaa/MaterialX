#if VERIFY
import SwiftUI
@MainActor func verifyGameMapping(){
    let pad=GameControls()
    var events=[(UInt8,CGPoint,UInt64)]()
    pad.output={events.append(($0,$1,$2))}
    let portrait=CGSize(width:400,height:800)
    pad.configure("test",portrait)
    precondition(!pad.key(13,true))
    pad.enabled=true
    precondition(pad.key(13,true) && pad.key(13,true))
    precondition(events.count==2 && events[0].0==0 && events[1].0==2)
    let delta=events[0].1.y-events[1].1.y
    _=pad.key(2,true)
    let p=events.last!.1
    precondition(abs((p.x-events[0].1.x)*400-(events[0].1.y-p.y)*800)<0.01)
    _=pad.key(49,true)
    precondition(events.last!.2 != events[0].2 && events.last!.0==0)
    pad.configure("test",CGSize(width:800,height:400))
    precondition(events.suffix(2).allSatisfy{$0.0==1} && pad.active.isEmpty)
    pad.controller(x:0,y:1,buttons:[1])
    precondition(pad.active.count==2 && abs((pad.points[0].y-pad.active[0]!.y)-2*delta)<0.001)
    _=pad.key(49,true)
    pad.controller(x:0,y:0,buttons:[])
    precondition(pad.active.count==1)
    pad.editing=true
    precondition(pad.active.isEmpty && !pad.key(13,true))
    pad.place(1,CGPoint(x:0.48,y:0.39))
    pad.save()
    pad.configure("test",portrait)
    precondition(pad.points[1].x != 0.48)
    pad.configure("test",CGSize(width:800,height:400))
    precondition(pad.points[1].x==0.48)
    pad.reset();pad.save()
    print("Game controls passed movement, aspect, multi-touch, focus reset and layout persistence")
}
#endif
