import SwiftUI
import UniformTypeIdentifiers
import Translation

extension AvoCLI {
    static func shim(_ pkg:String)->URL?{
        let dir=app.deletingLastPathComponent().appendingPathComponent("Android Apps")
        let urls=(try? FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil)) ?? []
        return urls.first{url in
            guard url.pathExtension=="app",let b=Bundle(url:url) else{return false}
            return b.infoDictionary?["AvoAndroidPackage"] as? String==pkg && b.infoDictionary?["AvoHostApplication"] as? String==app.path && b.executableURL?.lastPathComponent=="AvoShim"
        }
    }
}
extension Dashboard{
    func window(_ pkg:String){
        run { [self] in
            if AvoCLI.shim(pkg)==nil{_=try await AvoCLI.run(["shortcuts",pkg])}
            guard let url=AvoCLI.shim(pkg) else{throw LocalError("Pixel Flight Deck could not find this app’s Mac window.")}
            _=try await NSWorkspace.shared.openApplication(at:url,configuration:.init())
            toast("Opened in a separate window")
        }
    }
    func importPackage(){
        let open=NSOpenPanel();open.prompt="Review package"
        let extensions=["apk","apkm","apks","xapk"]
        open.allowedContentTypes=extensions.compactMap{UTType(filenameExtension:$0)}
        guard open.runModal() == .OK,let file=open.url,extensions.contains(file.pathExtension.lowercased()) else{return}
        reviewPackage(file)
    }
    func reviewPackage(_ file:URL){
        guard file.isFileURL,["apk","apkm","apks","xapk"].contains(file.pathExtension.lowercased()),
              (try? file.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile)==true else{
            toast("Choose an Android package file");return
        }
        confirmation=ActionRequest(title:"Install \(file.lastPathComponent)?",message:"Only install packages you trust. This can replace an existing Android app."){[self] in
            _=try await AvoCLI.run(["install",file.path]);toast("Installation completed")
        }
    }
}

struct TranslationChoice:View {
    @State private var languages=[String:String]()
    @AppStorage("AvoTranslationTarget",store:UserDefaults(suiteName:"com.avodroid.WindowHost")) var selected=""
    var body:some View{
        Picker("Translate into",selection:$selected){
            Text("System language").tag("")
            ForEach(languages.keys.sorted{languages[$0]!<languages[$1]!},id:\.self){id in Text(languages[id] ?? id).tag(id)}
        }.task{
            let supported=await LanguageAvailability().supportedLanguages
            var options=[String:String]()
            for language in supported{
                let id=[language.languageCode?.identifier,language.script?.identifier,language.region?.identifier].compactMap{$0}.joined(separator:"-")
                options[id]=Locale.current.localizedString(forIdentifier:id) ?? id
            }
            languages=options
        }
    }
}

struct WindowFeatures:View{
    @EnvironmentObject var model:Dashboard
    @Environment(\.dismiss) var dismiss
    var body:some View{
        VStack(alignment:.leading,spacing:14){
            HStack{Text("Android app windows").font(.google(24,.semibold));Spacer();IconButton("xmark","Close"){dismiss()}.keyboardShortcut(.cancelAction)}
            Text("Choose a Mac window for game controls, translation, capture and Picture in Picture.").foregroundStyle(model.colors.sub)
            ScrollView{
                VStack{
                    ForEach(model.apps,id:\.self){app in
                        HStack{
                            AppIcon(package:app[0],size:34);Text(app[1]).lineLimit(1);Spacer()
                            Button("App settings ↗"){AvoCLI.open("app/"+app[0])}.pill()
                            Button("Open window"){dismiss();model.window(app[0])}.pill(true)
                        }.padding(.vertical,4)
                    }
                }
            }.frame(maxHeight:190)
            Divider()
            ForEach([["Key mapping editor","⇧⌘K"],["Translate screen","⇧⌘T"],["Start or stop recording","⇧⌘R"],["Save screenshot","⇧⌘S"],["Set location","⌥⌘L"],["Shake","⌃⌘Z"],["Rotate","⌘R"]],id:\.self){row in
                HStack{Text(row[0]);Spacer();Text(row[1]).foregroundStyle(model.colors.sub).monospaced()}
            }
            Text("These shortcuts work in the selected Android app window. Its View and Controls menus include gamepad support, phone style and window pinning.").foregroundStyle(model.colors.sub)
        }.padding(25).frame(width:540)
    }
}
