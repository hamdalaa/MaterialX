import SwiftUI

struct ThemeCatalog:Decodable{
    let tones:[String]
    let patterns:[String]
    static let shared:ThemeCatalog = {
        let file=Bundle.main.url(forResource:"themes",withExtension:"json")!
        return try! JSONDecoder().decode(ThemeCatalog.self,from:Data(contentsOf:file))
    }()
}

struct Palette {
    static let colors:[String:[String:Color]] = {
        let file=Bundle.main.url(forResource:"colors",withExtension:"json")!
        let raw=try! JSONDecoder().decode([String:[String:String]].self,from:Data(contentsOf:file))
        return raw.mapValues{tokens in
            tokens.mapValues{value in
                let rgb=UInt32(value.dropFirst(),radix:16) ?? 0
                return Color(.sRGB,red:Double(rgb>>16)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255)
            }
        }
    }()
    let name:String
    init(_ tone:String,_ dark:Bool){name=tone+(dark ? "1":"0")}
    subscript(_ key:String)->Color {Self.colors[name]?[key] ?? .gray}
    var bg:Color{self["bg"]};var panel:Color{self["panel"]};var ink:Color{self["ink"]}
    var sub:Color{self["sub"]};var soft:Color{self["soft"]};var tint:Color{self["tint"]}
    var green:Color{self["green"]};var line:Color{self["line"]};var accent:Color{self["accent"]}
    var danger:Color{name.hasSuffix("1") ? Color(red:1,green:0.62,blue:0.6):Color(red:0.72,green:0.13,blue:0.13)}
}
extension Font{
    static func google(_ size: CGFloat, _ weight:Font.Weight = .regular)->Font {.custom("GoogleSansFlex-Regular",size:size).weight(weight)}
}
private struct SurfaceStyle:ViewModifier{
    @EnvironmentObject var model:Dashboard
    let padding:CGFloat
    func body(content:Content)->some View{
        content.padding(padding).frame(maxWidth:.infinity,alignment:.leading).background(model.colors.panel,in:RoundedRectangle(cornerRadius:27))
    }
}
private struct PillButton:ButtonStyle{
    @EnvironmentObject var model:Dashboard
    @Environment(\.isEnabled) var enabled
    @Environment(\.accessibilityReduceMotion) var reduced
    var primary:Bool
    func makeBody(configuration:Configuration)->some View{
        let c=model.colors
        configuration.label.font(.google(14,.medium)).lineLimit(1).padding(.horizontal,16).frame(minHeight:39)
            .foregroundStyle(primary ? c["on"]:c.ink)
            .background(primary ? c.accent:c.soft,in:Capsule())
            .opacity(enabled ? 1:0.45).scaleEffect(configuration.isPressed ? 0.96:1)
            .animation(reduced ? nil:.easeOut(duration:0.13),value:configuration.isPressed)
    }
}
extension View {
    func panel(_ padding:CGFloat=22)->some View{modifier(SurfaceStyle(padding:padding))}
    func pill(_ primary:Bool=false)->some View{buttonStyle(PillButton(primary:primary))}
}
struct IconButton:View {
    @EnvironmentObject private var model:Dashboard
    @State private var hover=false
    var symbol:String
    var label:String
    var action:()->Void
    init(_ symbol:String,_ label:String,_ action:@escaping ()->Void){self.symbol=symbol;self.label=label;self.action=action}
    var body:some View{
        Button(action:action){Image(systemName:symbol).font(.system(size:17,weight:.medium)).frame(width:37,height:37).background(hover ? model.colors.tint:.clear,in:Circle()).contentShape(Circle())}
            .buttonStyle(Feel()).help(label).accessibilityLabel(label).onHover{hover=$0}
    }
}
struct AppIcon:View{
    let package:String
    let size:CGFloat
    @State private var image:NSImage?
    private static let cache=NSCache<NSString,NSImage>()
    var body:some View{
        Group{
            if let image {Image(nsImage:image).resizable().scaledToFit()}
            else {Image(systemName:"app").font(.title2)}
        }.frame(width:size,height:size).clipShape(RoundedRectangle(cornerRadius:size*0.22)).task(id:package){
            image=Self.cache.object(forKey:package as NSString)
            if image==nil,let data=try? await Local.request("icon",["pkg":package]),let icon=NSImage(data:data){
                Self.cache.setObject(icon,forKey:package as NSString);image=icon
            }
        }
    }
}

@MainActor enum Artwork {
    private static let loaded=NSCache<NSString,NSImage>()
    static func image(_ name:String)->Image{
        if let existing=loaded.object(forKey:name as NSString){return Image(nsImage:existing)}
        guard let url=Bundle.main.url(forResource:name,withExtension:"png"),let asset=NSImage(contentsOf:url) else{return Image(systemName:"photo")}
        loaded.setObject(asset,forKey:name as NSString,cost:Int(asset.size.width*asset.size.height*4))
        return Image(nsImage:asset)
    }
}

struct Feel:ButtonStyle{
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover=false
    func makeBody(configuration:Configuration)->some View{
        configuration.label
            .brightness(hover ? 0.035:0)
            .scaleEffect(reduced ? 1:configuration.isPressed ? 0.94:hover ? 1.025:1)
            .animation(reduced ? nil:.spring(duration:0.24,bounce:0.24),value:configuration.isPressed)
            .animation(reduced ? nil:.easeOut(duration:0.15),value:hover)
            .onHover{hover=$0}
    }
}
