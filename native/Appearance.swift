import SwiftUI
import ImageIO

// Decode off the main actor. Keep showing the previous artwork until its replacement is ready.
private actor WallpaperStore {
    static let shared=WallpaperStore()
    private let cache=NSCache<NSString,CGImage>()
    init(){cache.totalCostLimit=56*1024*1024}
    func load(_ name:String)->CGImage?{
        if let hit=cache.object(forKey:name as NSString){return hit}
        guard !Task.isCancelled,
              let url=Bundle.main.url(forResource:name,withExtension:"png"),
              let source=CGImageSourceCreateWithURL(url as CFURL,nil),
              let image=CGImageSourceCreateImageAtIndex(source,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary) else{return nil}
        cache.setObject(image,forKey:name as NSString,cost:image.bytesPerRow*image.height)
        return image
    }
}


struct DeskPattern:View{
    static let choices=ThemeCatalog.shared.patterns
    let pattern:String
    let c:Palette
    var preview=false
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var loaded:CGImage?
    var body:some View{
        let name=(preview ? "preview-":"")+(pattern=="Bloom" ? "":pattern)+c.name
        c["wash"].overlay{
            if let loaded{
                Image(decorative:loaded,scale:1).resizable().scaledToFill()
                    .id(ObjectIdentifier(loaded)).transition(.opacity)
            }
        }.clipped().task(id:name){
            let image=pattern=="Plain" ? nil:await WallpaperStore.shared.load(name)
            guard !Task.isCancelled else{return}
            withAnimation(reduced || (loaded==nil && preview) ? nil:.easeInOut(duration:0.22)){
                loaded=image
            }
        }
    }
}

struct PalettePicker:View{
    @EnvironmentObject var m:Dashboard
    @Environment(\.accessibilityReduceMotion) var reduced
    @Namespace var namespace
    var c:Palette{m.colors}
    var body:some View{
        VStack(alignment:.leading,spacing:10){
            Text("Choose a color for the dashboard and its wallpaper.").font(.google(15)).foregroundStyle(c.sub)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:5),count:6),spacing:5){
                ForEach(ThemeCatalog.shared.tones,id:\.self){tone in
                    let p=Palette(tone,m.dark), selected=m.tone==tone
                    Button{m.tone=tone}label:{
                        VStack(spacing:5){
                            HStack(spacing:0){
                                VStack(spacing:0){p["leaf"];p["bloom"]}
                                p["petal"]
                            }.frame(width:42,height:42).clipShape(Circle())
                            .overlay{
                                if selected{
                                    Image(systemName:"checkmark").font(.system(size:15,weight:.bold))
                                        .foregroundStyle(p["on"]).frame(width:25,height:25).background(p.accent,in:Circle())
                                        .transition(.scale.combined(with:.opacity))
                                }
                            }
                            Text(tone.capitalized).font(.google(13,.medium)).lineLimit(1).minimumScaleFactor(0.8)
                        }.frame(maxWidth:.infinity).padding(.vertical,8).contentShape(Rectangle())
                         .background{if selected{RoundedRectangle(cornerRadius:22).fill(c.soft).matchedGeometryEffect(id:"swatch",in:namespace)}}
                    }.buttonStyle(Feel()).accessibilityAddTraits(selected ? .isSelected:[])
                }
            }
            .animation(reduced ? nil:.smooth(duration:0.23),value:m.tone)
            Text("Wallpaper").font(.google(16,.semibold)).padding(.top,4)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:4),spacing:10){
                ForEach(DeskPattern.choices,id:\.self){name in
                    let selected=m.pattern==name
                    Button{m.pattern=name}label:{
                        VStack(spacing:4){
                            DeskPattern(pattern:name,c:c,preview:true).frame(height:55)
                                .clipShape(RoundedRectangle(cornerRadius:17))
                                .overlay(RoundedRectangle(cornerRadius:17).strokeBorder(selected ? c.accent:c.line,lineWidth:selected ? 3:1))
                            Text(name).font(.google(13,.medium)).foregroundStyle(selected ? c.accent:c.sub)
                        }
                    }.buttonStyle(Feel()).accessibilityAddTraits(selected ? .isSelected:[])
                }
            }
            .animation(reduced ? nil:.easeOut(duration:0.18),value:m.pattern)
        }
    }
}

struct DeskPreferences:View{
    @EnvironmentObject var m:Dashboard
    @ObservedObject var phone:Phone
    @ObservedObject var game:GameControls
    var body:some View{
        VStack(alignment:.leading,spacing:16){
            HStack{
                Text("Color palette").font(.google(20,.semibold))
                Spacer()
                Toggle("Dark mode",isOn:$m.dark).toggleStyle(.switch)
            }
            PalettePicker()
        }.panel()
        VStack(spacing:15){
            HStack{
                Image(systemName:"video").font(.title2)
                VStack(alignment:.leading,spacing:4){
                    Text("Compact video").font(.google(16,.medium))
                    Text("Limit the long edge to 1280 pixels. Standard video supports up to 1920.").foregroundStyle(m.colors.sub)
                }
                Spacer()
                Toggle("Compact video",isOn:$phone.compact).labelsHidden().toggleStyle(.switch)
            }
            Divider()
            HStack{
                Label("Open phone window at launch",systemImage:"macwindow").font(.google(15,.medium))
                Spacer()
                Toggle("Open at launch",isOn:$m.openPhone).labelsHidden().toggleStyle(.switch)
            }
            HStack{
                Label("Game controls",systemImage:"gamecontroller").font(.google(15,.medium))
                Spacer();Text("⇧⌘K").foregroundStyle(m.colors.sub)
                Toggle("Game controls",isOn:$game.enabled).labelsHidden().toggleStyle(.switch)
            }
        }.panel()
    }
}
