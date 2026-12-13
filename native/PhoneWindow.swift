import SwiftUI

@MainActor final class PhoneWindow:NSObject,NSWindowDelegate{
    private weak var model:Dashboard?
    private(set) var window:NSWindow?
    init(_ model:Dashboard){self.model=model}
    func show(){
        guard let model else{return}
        if let window{
            window.deminiaturize(nil);window.makeKeyAndOrderFront(nil);model.phone.game.focus()
            return
        }
        model.phone.fullscreen=false
        model.phoneVisible=true
        model.detached=true
        let w=NSWindow(contentRect:NSRect(x:0,y:0,width:390,height:780),
                       styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
        window=w
        w.title="Pixel Flight Deck — Phone";w.isReleasedWhenClosed=false;w.delegate=self
        w.contentMinSize=NSSize(width:290,height:245)
        w.titlebarAppearsTransparent=true
        w.contentView=NSHostingView(rootView:PhoneScene(phone:model.phone,game:model.phone.game).environmentObject(model))
        fit();w.center();w.makeKeyAndOrderFront(nil)
        model.phone.game.focus()
    }
    func fit(){
        guard let w=window,!w.styleMask.contains(.fullScreen),let model else{return}
        let available=(w.screen ?? NSScreen.main)?.visibleFrame ?? CGRect(x:0,y:0,width:1000,height:840)
        let limit=available.size
        let center=CGPoint(x:w.frame.midX,y:w.frame.midY)
        let dim=model.phone.size
        let ratio=dim.width/dim.height
        let h=min(limit.height-116,(limit.width-60)/ratio,ratio>1 ? 510:790)
        w.setContentSize(NSSize(width:max(290,h*ratio+16),height:h+64))
        if w.isVisible{
            let size=w.frame.size
            w.setFrameOrigin(CGPoint(x:max(available.minX,min(available.maxX-size.width,center.x-size.width/2)),
                                     y:max(available.minY,min(available.maxY-size.height,center.y-size.height/2))))
        }
    }
    func dock(){
        guard let model else{return}
        model.page = .device
        window?.close()
        if let main=NSApp.windows.first(where:{$0.title=="Pixel Flight Deck"}){
            main.deminiaturize(nil);main.makeKeyAndOrderFront(nil)
        }else{model.reopenDashboard?()}
    }
    func windowWillClose(_ notification:Notification){
        model?.phone.game.surface?.cancelInput()
        window?.contentView=nil;window=nil
        model?.detached=false
    }
    func windowDidMiniaturize(_ notification:Notification){model?.phoneVisible=false}
    func windowDidDeminiaturize(_ notification:Notification){model?.phoneVisible=true}
}

struct PhoneScene:View{
    @EnvironmentObject var m:Dashboard
    @ObservedObject var phone:Phone
    @ObservedObject var game:GameControls
    @State private var pinned=false
    var c:Palette{m.colors}
    var body:some View{
        VStack(spacing:4){
            GeometryReader{g in
                let h=min(g.size.height,g.size.width*phone.size.height/phone.size.width)
                ZStack{
                    if m.running && !m.views.isEmpty{
                        PlayScreen(phone:phone,game:game)
                            .frame(width:h*phone.size.width/phone.size.height,height:h)
                            .background(.black).clipShape(RoundedRectangle(cornerRadius:19))
                    }else{Text(m.offline.isEmpty ? "Waiting for Android…":m.offline)}
                    if phone.paused{Button("Resume",systemImage:"play.fill"){phone.pause()}.pill(true)}
                }.frame(width:g.size.width,height:g.size.height)
            }
            HStack(spacing:3){
                if game.editing{EditBar(game:game)}
                else{
                    IconButton("chevron.left","Back"){phone.key(4)}
                    IconButton("house","Home"){phone.key(3)}
                    IconButton("square","Recent apps"){phone.key(187)}
                    GameButton(game:game)
                    IconButton(pinned ? "pin.fill":"pin","Keep on top"){
                        pinned.toggle();m.phoneWindow.window?.level=pinned ? .floating:.normal
                    }
                    Menu{
                        Button("Return to dashboard"){m.phoneWindow.dock()}
                        Button("Fit window to phone"){m.phoneWindow.fit()}
                        Button("Save screenshot"){m.capture()}
                        Button(phone.paused ? "Resume":"Pause"){phone.pause()}
                        Menu("Rotation"){
                            ForEach(["auto","0","90","180","270"],id:\.self){a in
                                Button(a=="auto" ? "Auto":a+"°"){m.rotate(a)}
                            }
                        }
                        Menu("Display"){
                            ForEach(m.views.compactMap{$0["display"] as? Int},id:\.self){n in
                                Button(n==0 ? "Main display":"Display \(n)"){m.display=n}
                            }
                        }
                        Button("Volume up"){phone.key(24)}
                        Button("Volume down"){phone.key(25)}
                    }label:{Image(systemName:"ellipsis.circle").font(.system(size:18))}
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().frame(width:37).help("Phone options")
                }
            }.frame(height:44).padding(.horizontal,6).background(c.panel,in:Capsule())
        }.padding(8).background(c.bg).foregroundStyle(c.ink).font(.google(14)).tint(c.accent)
        .preferredColorScheme(m.dark ? .dark:.light)
        .onChange(of:phone.size){_,_ in m.phoneWindow.fit()}
        .task{
            while !Task.isCancelled{
                if !m.visible && m.phoneVisible && !NSApp.isHidden{await m.refresh()}
                try? await Task.sleep(for:.seconds(3.5))
            }
        }
    }
}
