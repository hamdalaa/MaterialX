import SwiftUI
import GameController

// Coordinates are fractions of the decoded frame. Pointer zero on this map is
// the virtual stick. Mouse input keeps its own reserved scrcpy pointer ID.
@MainActor final class GameControls:ObservableObject {
    static let labels=["WASD","Space","J","K","L","Q","E"]
    static let buttons=["Stick","A","B","X","Y","LB","RB"]
    static let defaults=[CGPoint(x:0.19,y:0.73),CGPoint(x:0.81,y:0.81),CGPoint(x:0.915,y:0.705),
                         CGPoint(x:0.705,y:0.705),CGPoint(x:0.81,y:0.60),CGPoint(x:0.14,y:0.25),CGPoint(x:0.86,y:0.25)]
    private let keys:[UInt16:Int]=[49:1,38:2,40:3,37:4,12:5,14:6]
    private let directions:[UInt16:CGPoint]=[13:.init(x:0,y:-1),126:.init(x:0,y:-1),1:.init(x:0,y:1),125:.init(x:0,y:1),
                                             0:.init(x:-1,y:0),123:.init(x:-1,y:0),2:.init(x:1,y:0),124:.init(x:1,y:0)]
    @Published var enabled=false {didSet{if !enabled{release();editing=false}else{focus()}}}
    @Published var editing=false {didSet{release();if !editing{focus()}}}
    @Published var hints = !UserDefaults.standard.bool(forKey:"hideTouchTargets") {
        didSet{UserDefaults.standard.set(!hints,forKey:"hideTouchTargets")}
    }
    @Published var points=defaults
    private(set) var active=[Int:CGPoint]()
    let feedback=Feedback()
    final class Feedback:ObservableObject{
        @Published var down=Set<Int>()
    }
    @Published private(set) var controllerName=""
    @Published private(set) var package=""
    var output:((UInt8,CGPoint,UInt64)->Void)?
    var blocked=false
    weak var surface:TouchSurface?
    private var size=CGSize(width:1,height:2)
    private var profile=""
    private var held=Set<UInt16>()
    private var stick=CGPoint.zero
    private var pressed=Set<Int>()
    private weak var pad:GCExtendedGamepad?
    private var observers=[NSObjectProtocol]()

    func configure(_ name:String,_ frame:CGSize){
        guard frame.width>0,frame.height>0 else{return}
        let id="controls.v1."+name+(frame.width>frame.height ? ".wide":".tall")
        if size != frame{release();size=frame}
        guard id != profile else{return}
        if editing{save()}
        release();profile=id;package=name
        let data=UserDefaults.standard.data(forKey:id) ?? Data()
        if let saved=try? JSONDecoder().decode([CGPoint].self,from:data),saved.count==Self.defaults.count,
           saved.allSatisfy({(0...1).contains($0.x) && (0...1).contains($0.y)}){points=saved}
        else{reset()}
    }
    func place(_ i:Int,_ p:CGPoint){
        let k:CGFloat=i==0 ? 0.14:0.067
        let x=k*min(size.width,size.height)/size.width,y=k*min(size.width,size.height)/size.height
        points[i]=CGPoint(x:max(x,min(1-x,p.x)),y:max(y,min(1-y,p.y)))
    }
    func reset(){points=Self.defaults}
    func save(){
        if !profile.isEmpty{UserDefaults.standard.set(try? JSONEncoder().encode(points),forKey:profile)}
        editing=false
    }
    func focus(){
        DispatchQueue.main.async{[weak self] in
            guard let self,self.enabled,!self.editing,!self.blocked,let surface=self.surface,let w=surface.window,w.isKeyWindow,w.attachedSheet==nil else{return}
            w.makeFirstResponder(surface)
        }
    }
    func key(_ code:UInt16,_ down:Bool)->Bool{
        guard enabled,!editing,!blocked,keys[code] != nil || directions[code] != nil else{return false}
        guard held.contains(code) != down else{return true}
        if down{held.insert(code)}else{held.remove(code)}
        update();return true
    }
    func controller(x:CGFloat,y:CGFloat,buttons:Set<Int>){
        guard enabled,!editing else{return}
        stick=hypot(x,y)>0.16 ? CGPoint(x:x,y:-y):.zero
        pressed=buttons;update()
    }
    private func update(){
        var movement=stick, targets=pressed
        for code in held{
            if let d=directions[code]{movement.x+=d.x;movement.y+=d.y}
            if let i=keys[code]{targets.insert(i)}
        }
        let length=hypot(movement.x,movement.y)
        if length>0{
            let r=min(size.width,size.height)*0.105/max(1,length)
            let center=points[0]
            if active[0]==nil{emit(0,0,center)}
            emit(0,2,CGPoint(x:center.x+movement.x*r/size.width,y:center.y+movement.y*r/size.height))
        }else if let last=active[0]{emit(0,1,last)}
        for i in 1..<points.count {
            if targets.contains(i) && active[i]==nil{emit(i,0,points[i])}
            if !targets.contains(i),let last=active[i]{emit(i,1,last)}
        }
    }
    private func emit(_ i:Int,_ action:UInt8,_ p:CGPoint){
        if action==2 && active[i]==p{return}
        active[i]=action==1 ? nil:p
        if action==0{feedback.down.insert(i)}
        if action==1{feedback.down.remove(i)}
        output?(action,p,UInt64(i+1))
    }
    func release(){
        held.removeAll();pressed.removeAll();stick = .zero
        for (i,p) in active{emit(i,1,p)}
    }
    func observeControllers(){
        for event in [NSNotification.Name.GCControllerDidConnect,.GCControllerDidDisconnect]{
            observers.append(NotificationCenter.default.addObserver(forName:event,object:nil,queue:.main){[weak self] _ in
                Task{@MainActor in self?.attach()}
            })
        }
        attach()
    }
    private func attach(){
        release();pad?.valueChangedHandler=nil
        let device=GCController.controllers().first{$0.extendedGamepad != nil}
        pad=device?.extendedGamepad
        controllerName=device == nil ? "":device?.vendorName ?? "Gamepad"
        device?.handlerQueue = .main
        pad?.valueChangedHandler={ [weak self] gamepad,_ in
            MainActor.assumeIsolated{
                guard let self,self.enabled,!self.editing,!self.blocked,self.pad === gamepad,let surface=self.surface,
                      let w=surface.window,w.isKeyWindow,w.firstResponder === surface,w.attachedSheet==nil else{return}
                let d=gamepad.dpad
                let axis=(d.xAxis.value != 0 || d.yAxis.value != 0) ? d:gamepad.leftThumbstick
                let buttons=[gamepad.buttonA,gamepad.buttonB,gamepad.buttonX,gamepad.buttonY,gamepad.leftShoulder,gamepad.rightShoulder]
                self.controller(x:CGFloat(axis.xAxis.value),y:CGFloat(axis.yAxis.value),
                                buttons:Set(buttons.indices.filter{buttons[$0].isPressed}.map{$0+1}))
            }
        }
    }
}

struct GameButton:View {
    @EnvironmentObject var model:Dashboard
    @ObservedObject var game:GameControls
    @State private var expanded=false
    var labeled=false
    var body:some View{
        let c=model.colors
        Button{expanded.toggle()} label:{
            HStack(spacing:7){
                Image(systemName:game.enabled ? "gamecontroller.fill":"gamecontroller").font(.system(size:18,weight:.medium))
                if labeled{Text("Game controls").font(.google(13,.semibold)).lineLimit(1).minimumScaleFactor(0.88)}
            }.padding(.horizontal,labeled ? 9:0).frame(width:labeled ? 153:37,height:37)
            .foregroundStyle(game.enabled ? c["on"]:c.ink)
            .background(game.enabled ? c.accent:Color.clear,in:Capsule()).contentShape(Capsule())
        }.buttonStyle(Feel()).accessibilityLabel("Game controls").help("Game controls  ⇧⌘K")
        .popover(isPresented:$expanded){
            VStack(alignment:.leading,spacing:15){
                HStack{
                    Text("Game controls").font(.google(21,.semibold))
                    Spacer()
                    Toggle("Enable",isOn:$game.enabled).labelsHidden().toggleStyle(.switch)
                }
                let title=model.apps.first{$0[0]==game.package}?[1] ?? game.package
                Label(title.isEmpty ? "Current display":title,systemImage:"iphone").lineLimit(1).foregroundStyle(c.sub)
                VStack(spacing:10){
                    ForEach([["Move","WASD  /  ↑←↓→","Left stick"],["Actions","Space  J  K  L","A  B  X  Y"],["Shoulders","Q  E","LB  RB"]],id:\.self){row in
                        HStack{
                            Text(row[0]).foregroundStyle(c.sub)
                            Spacer()
                            Text(row[1]).font(.google(13,.semibold))
                            Text(row[2]).frame(width:70,alignment:.trailing)
                        }
                    }
                }.padding(14).background(c.soft,in:RoundedRectangle(cornerRadius:19))
                Label(game.controllerName.isEmpty ? "No controller connected":game.controllerName,systemImage:"gamecontroller").foregroundStyle(c.sub)
                Toggle("Show touch targets",isOn:$game.hints).toggleStyle(.switch)
                Text("Drag targets onto the game buttons. Layouts are saved for each app and orientation. Esc turns controls off.")
                    .foregroundStyle(c.sub).fixedSize(horizontal:false,vertical:true)
                Button{expanded=false;game.enabled=true;game.editing=true}label:{
                    Label("Edit layout",systemImage:"move.3d").frame(maxWidth:.infinity)
                }.pill(true)
            }.font(.google(13,.medium)).foregroundStyle(c.ink).tint(c.accent).padding(20).frame(width:340).background(c.panel).environmentObject(model)
        }.onChange(of:expanded){_,open in if !open{game.focus()}}
    }
}

struct PlayScreen:View {
    let phone:Phone
    @ObservedObject var game:GameControls
    var body:some View{
        ScreenView(phone:phone).allowsHitTesting(!game.editing)
            .overlay{
                if game.enabled && (game.editing || game.hints){
                    Targets(game:game,feedback:game.feedback).allowsHitTesting(game.editing)
                }
            }
    }
}
private struct Targets:View {
    @ObservedObject var game:GameControls
    @ObservedObject var feedback:GameControls.Feedback
    @EnvironmentObject var model:Dashboard
    @Environment(\.accessibilityReduceMotion) var reduced
    var body:some View{
        GeometryReader{g in
            let s=g.size, unit=min(1,min(s.width,s.height)/330)
            ZStack{
                if game.editing{Color.black.opacity(0.22)}
                ForEach(game.points.indices,id:\.self){i in
                    let p=game.points[i],pressed=feedback.down.contains(i)
                    let diameter:CGFloat=(i==0 ? 72:43)*unit
                    VStack(spacing:0){
                        Text(GameControls.labels[i]).font(.google((i==0 ? 14:10)*unit,.bold))
                        if game.editing{Text(GameControls.buttons[i]).font(.google(10*unit,.medium))}
                    }.frame(width:diameter,height:diameter)
                    .foregroundStyle(pressed ? model.colors["on"]:.white)
                    .background(pressed ? model.colors.accent:.black.opacity(0.65),in:Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.88),lineWidth:1.5))
                    .opacity(game.editing || pressed ? 1:0.63)
                    .scaleEffect(pressed && !reduced ? 0.88:1)
                    .animation(reduced ? nil:.snappy(duration:0.14),value:pressed)
                    .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("screen")).onChanged{v in
                        game.place(i,.init(x:v.location.x/max(s.width,1),y:v.location.y/max(s.height,1)))
                    })
                    .position(x:p.x*s.width,y:p.y*s.height)
                }
            }.frame(width:s.width,height:s.height).coordinateSpace(name:"screen")
        }
    }
}
struct EditBar:View {
    @ObservedObject var game:GameControls
    var body:some View{
        HStack{
            Button("Reset"){game.reset()}.pill()
            Button("Done",systemImage:"checkmark"){game.save()}.pill(true)
        }
    }
}
