import SwiftUI

// Keep profile and per-app editors on the same field definitions as GraphicsSettings.
private struct GraphicsField: Identifiable {
    let id: String
    let title: String
    let options: [String]
    var range: ClosedRange<Int>?
    var step = 1
    init(_ id: String, _ title: String, _ options: [String]) {
        self.id = id; self.title = title; self.options = options
    }
    init(_ id: String, _ title: String, _ range: ClosedRange<Int>, _ step: Int = 1) {
        self.init(id, title, []); self.range = range; self.step = step
    }

    static let ratios = ["matchWindow", "16:9", "16:10", "20:9", "4:3"]
    static let fields = [
        Self("mode", "Screen sizing", ["followWindow", "fixed", "deviceProfile"]),
        Self("orientation", "Orientation", ["portrait", "landscape"]),
        Self("followAspectRatio", "Window aspect ratio", ratios),
        Self("renderScale", "Render scale", 50...100),
        Self("shortSide", "Short side", 360...2160, 2),
        Self("aspectRatio", "Fixed aspect ratio", ratios),
        Self("interfaceScale", "Interface size", 75...150),
        Self("filter", "Upscaling", ["metalFXSpatial", "bilinear", "nearest"]),
        Self("antiAliasing", "Anti-aliasing", ["off", "fxaa", "ssaa2x", "ssaa4x"]),
        Self("sharpness", "Sharpness", 0...100)
    ]
    static let hud = Self("performanceHUD", "Performance display", ["off", "fps", "detailed"])
    static let profile = Self("profile", "Profile", ["auto", "apps", "games", "phone"])
    static let names = ["matchWindow":"Match window", "followWindow":"Follow window", "fixed":"Fixed resolution",
                        "deviceProfile":"Phone display", "gpu":"GPU", "standard":"Standard", "auto":"Automatic", "nearest":"Nearest neighbor",
                        "metalFXSpatial":"MetalFX Spatial", "fps":"Frame rate", "fxaa":"FXAA",
                        "ssaa2x":"SSAA 2×", "ssaa4x":"SSAA 4×"]
    func label(_ raw: String) -> String {
        if range != nil { return raw + (id == "shortSide" ? " px" : "%") }
        return Self.names[raw] ?? raw.capitalized
    }
}

private struct GraphicsControl: View {
    let field: GraphicsField
    @Binding var value: String
    var body: some View {
        HStack(spacing: 12) {
            Text(field.title).frame(minWidth: 136, alignment: .leading)
            Spacer(minLength: 0)
            if let range = field.range {
                let number = Binding<Double>(
                    get: { Double(Int(value) ?? range.lowerBound) },
                    set: { value = String(Int($0.rounded())) })
                Slider(value: number, in: Double(range.lowerBound)...Double(range.upperBound), step: Double(field.step))
                    .frame(maxWidth: 270).accessibilityLabel(field.title)
                Text(field.label(value)).monospacedDigit().frame(width: 75, alignment: .trailing)
                Stepper(field.title, value: number, in: Double(range.lowerBound)...Double(range.upperBound), step: Double(field.step))
                    .labelsHidden()
            } else {
                Picker(field.title, selection: $value) {
                    if !field.options.contains(value) { Text(value.isEmpty ? "Choose…" : value).tag(value) }
                    ForEach(field.options, id: \.self) { Text(field.label($0)) }
                }.labelsHidden().frame(width: 215)
            }
        }
    }
}

struct GraphicsPane: View {
    @EnvironmentObject private var settings: AvoSettings
    @EnvironmentObject private var model: Dashboard
    @State private var profile = "appGraphics"
    @State private var package = ""
    @State private var overrideField = "profile"
    @State private var draft = ""
    @State private var overrides: [String:String] = [:]
    @State private var cacheSize = ""
    @State private var cacheError = ""
    @State private var appError = ""
    @State private var busy = false
    @State private var resetApp = false
    @State private var clearCache = false

    private var choices: [GraphicsField] { [.profile] + GraphicsField.fields }
    private var field: GraphicsField { choices.first { $0.id == overrideField } ?? .profile }
    private var packages: [String] {
        let saved = (settings.config["graphicsOverrides"] as? [String:Any] ?? [:]).keys
        return Set(model.apps.map { $0[0] }).union(saved).sorted()
    }
    private func binding(_ path: String) -> Binding<String> {
        Binding(get: { settings.value(path) }, set: { settings.set(path, $0) })
    }
    private var visibleFields: [GraphicsField] {
        let mode = settings.value(profile + ".mode")
        return GraphicsField.fields.filter {
            switch $0.id {
            case "shortSide", "aspectRatio": return mode == "fixed"
            case "renderScale", "followAspectRatio": return mode == "followWindow"
            case "interfaceScale": return mode != "deviceProfile"
            default: return true
            }
        }
    }
    private var rendererPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Renderer and windows").font(.google(19, .semibold))
            GraphicsControl(field: GraphicsField("rendererMode", "Renderer", ["auto","gpu","software"]), value: binding("rendererMode"))
            GraphicsControl(field: GraphicsField("glesVersion", "OpenGL ES", ["2.0","3.0","3.1","3.2"]), value: binding("glesVersion"))
            Text("Restart Android to apply renderer or OpenGL ES changes.").foregroundStyle(model.colors.sub)
            GraphicsControl(field: GraphicsField("fpsLimit", "Frame cap (FPS)", ["30"] + (60...120).map(String.init)), value: binding("fpsLimit"))
            GraphicsControl(field: GraphicsField("appBarStyle", "App bar", ["standard","phone"]), value: binding("appBarStyle"))
            HStack {
                Text("New window size")
                Spacer()
                TextField("Width", text: binding("defaultWindowSize.width")).frame(width: 74)
                Text("×")
                TextField("Height", text: binding("defaultWindowSize.height")).frame(width: 74)
                Text("pt").foregroundStyle(model.colors.sub)
            }
            if ["width","height"].contains(where: { (Int(settings.value("defaultWindowSize." + $0)) ?? 0) < 240 }) {
                Text("Enter whole numbers of at least 240 points.").foregroundStyle(model.colors.danger)
            }
        }.panel()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            rendererPanel
            VStack(alignment: .leading, spacing: 18) {
                Text("Window profiles").font(.google(19, .semibold))
                Picker("Profile", selection: $profile) {
                    Text("Apps").tag("appGraphics")
                    Text("Games").tag("gameGraphics")
                    Text("Phone").tag("phoneGraphics")
                }.pickerStyle(.segmented).labelsHidden()
                ForEach(visibleFields) { item in
                    GraphicsControl(field: item, value: binding(profile + "." + item.id))
                }
                if settings.value(profile + ".mode") == "deviceProfile" {
                    Text("Uses the phone’s display size and density. The display follows the window if the device profile has no screen.")
                        .foregroundStyle(model.colors.sub)
                }
                Divider()
                GraphicsControl(field: .hud, value: binding("performanceHUD"))
                Text("The performance display appears in Android windows.").foregroundStyle(model.colors.sub)
            }.panel()
            appEditor
            cachePanel
        }.tint(model.colors.accent)
        .task { await loadCache() }
    }

    private var appEditor: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Per-app graphics").font(.google(19, .semibold))
            Text("App changes apply separately. Unchanged fields follow the selected profile.").foregroundStyle(model.colors.sub)
            Picker("Application", selection: $package) {
                Text("Choose an app…").tag("")
                ForEach(packages, id: \.self) { id in
                    let label = model.apps.first { $0[0] == id }?[1]
                    Text(label.map { "\($0) · \(id)" } ?? id).tag(id)
                }
            }
            if !package.isEmpty {
                if overrides.isEmpty && appError.isEmpty {
                    Text("Using automatic settings").foregroundStyle(model.colors.sub)
                }
                ForEach(choices.filter { overrides[$0.id] != nil }) { item in
                    HStack {
                        Text(item.title)
                        Spacer()
                        Text(item.label(overrides[item.id] ?? "")).foregroundStyle(model.colors.sub)
                        Button("Inherit") { apply(item.id + (item.id == "profile" ? "=auto" : "=null")) }
                            .buttonStyle(.plain).foregroundStyle(model.colors.accent)
                    }
                }
                Divider()
                Picker("Edit", selection: $overrideField) {
                    ForEach(choices) { Text($0.title).tag($0.id) }
                }.onChange(of: overrideField) { updateDraft() }
                GraphicsControl(field: field, value: $draft)
                HStack {
                    Button("Apply to app") { apply(overrideField + "=" + draft) }.pill(true).disabled(draft.isEmpty)
                    if !overrides.isEmpty { Button("Reset app") { resetApp = true }.pill() }
                }
            }
            if !appError.isEmpty { Text(appError).foregroundStyle(model.colors.danger) }
        }.disabled(busy).panel()
        .task(id: package) { await readApp(package) }
        .alert("Reset this app’s graphics?", isPresented: $resetApp) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive) { apply("reset") }
        } message: { Text("Remove all graphics overrides for \(package) and return to automatic settings.") }
    }

    private func updateDraft() {
        let base = ["apps":"appGraphics", "games":"gameGraphics", "phone":"phoneGraphics"][overrides["profile"] ?? ""] ?? profile
        draft = overrides[overrideField] ?? (overrideField == "profile" ? "auto" : settings.value(base + "." + overrideField))
    }

    private func readApp(_ id: String) async {
        overrides = [:]; appError = ""; draft = ""
        guard !id.isEmpty else { return }
        do {
            let result = try await AvoCLI.json(["app-graphics", id])
            guard !Task.isCancelled, package == id else { return }
            let changes = result["changes"] as? [String:Any] ?? [:]
            overrides = changes.mapValues { String(describing: $0) }
            overrides["profile"] = result["profile"] as? String
            updateDraft()
        } catch { if package == id { appError = error.localizedDescription } }
    }

    private func apply(_ assignment: String) {
        let id = package
        guard packages.contains(id), !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                _ = try await AvoCLI.run(["app-graphics", id, assignment])
                await settings.reload()
                await readApp(id)
                if appError.isEmpty { model.toast("App graphics updated") }
            } catch { appError = error.localizedDescription }
        }
    }

    private var cachePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("GPU shader cache").font(.google(19, .semibold))
                Spacer()
                Text(cacheSize).foregroundStyle(model.colors.sub)
                Button("Refresh") { Task { await loadCache() } }.pill()
                Button("Clear…") { clearCache = true }.pill()
            }
            if !cacheError.isEmpty { Text(cacheError).foregroundStyle(model.colors.danger) }
        }.disabled(busy).panel()
        .alert("Clear the GPU shader cache?", isPresented: $clearCache) {
            Button("Cancel", role: .cancel) {}
            Button("Clear cache", role: .destructive) { Task { await loadCache(clear: true) } }
        } message: { Text("Apps may run more slowly while shaders are rebuilt.") }
    }

    private func loadCache(clear: Bool = false) async {
        guard !busy else { return }
        busy = true; cacheError = ""
        defer { busy = false }
        do {
            if clear { _ = try await AvoCLI.run(["gpu-cache", "clear"]) }
            let info = try await AvoCLI.json(["gpu-cache"])
            if let bytes = info["bytes"] as? NSNumber {
                cacheSize = ByteCountFormatter.string(fromByteCount: bytes.int64Value, countStyle: .file)
            }
        } catch { cacheError = error.localizedDescription }
    }
}
