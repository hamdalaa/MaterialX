import SwiftUI
import AppKit

private typealias Schema = [String: Any]

private func toolLabel(_ key: String) -> String {
    let spaced = key.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression)
        .replacingOccurrences(of: "_", with: " ").lowercased()
    let words = ["apk":"APK", "cpu":"CPU", "gpu":"GPU", "wifi":"Wi-Fi", "fps":"FPS", "ms":"ms"]
    let label = spaced.split(separator: " ").map { words[String($0)] ?? String($0) }.joined(separator: " ")
    return label.prefix(1).uppercased() + label.dropFirst()
}

private struct CatalogItem: Identifiable {
    let id: String
    let summary: String
    let category: String

    init?(_ tool: Schema) {
        guard let name = tool["name"] as? String, name.hasPrefix("avo_") else { return nil }
        let key = String(name.dropFirst(4))
        id = key
        summary = tool["description"] as? String ?? ""
        let groups = [
            ("Lab", "^(apk_|assert_|lab_|test_|root)"),
            ("Apps", "^(app|user_apps|disabled|launch)"),
            ("Network", "network|signal|radio|wifi|cellular"),
            ("Recovery", "recovery|checkpoint|storage"),
            ("Performance", "cpu|memory|hardware|fps|thermal|graphics|gpu|balloon|refresh|power_policy"),
            ("Input", "tap|swipe|press|drag|type|keyboard|key|scroll|rotate|volume|media")
        ]
        category = groups.first { key.range(of: $0.1, options: .regularExpression) != nil }?.0 ?? "Device"
    }
}

struct ToolLibrary: View {
    @EnvironmentObject var model: Dashboard
    @State private var query = ""
    @State private var category = "All tools"
    @State private var catalog: [CatalogItem] = []
    private let categories = ["All tools", "Starred", "Device", "Apps", "Performance", "Network", "Lab", "Input", "Recovery"]

    private var pinned: Set<String> { Set(model.stars) }

    private var matches: [CatalogItem] {
        let pins = pinned
        let filter = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return catalog.filter { tool in
            guard category == "All tools" || category == tool.category ||
                (category == "Starred" && pins.contains(tool.id)) else { return false }
            let keywords = "avo_\(tool.id) \(toolLabel(tool.id)) \(tool.summary)"
            return filter.isEmpty || keywords.localizedCaseInsensitiveContains(filter)
        }.sorted { pins.contains($0.id) && !pins.contains($1.id) }
    }

    var body: some View {
        let tools = matches
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(model.colors.sub)
                    TextField("Search by name or function…", text: $query).textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel("Clear search")
                    }
                }.padding(.horizontal, 18).frame(height: 44).background(model.colors.panel, in: Capsule())
                Picker("Category", selection: $category) {
                    ForEach(categories, id: \.self) { Text($0) }
                }.labelsHidden().frame(width: 160)
            }
            HStack {
                Text("\(tools.count) of \(catalog.count) tools").foregroundStyle(model.colors.sub)
                Spacer()
                if !query.isEmpty || category != "All tools" {
                    Button("Reset filters") { query = ""; category = "All tools" }
                        .buttonStyle(.plain).foregroundStyle(model.colors.accent)
                }
            }
            if tools.isEmpty {
                Text(category == "Starred" && query.isEmpty ? "Star a tool to keep it here." : "No matching tools")
                    .foregroundStyle(model.colors.sub).padding(.vertical, 24)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 265), spacing: 14)], spacing: 14) {
                ForEach(tools) { tile($0) }
            }
        }.onChange(of: model.tools.count, initial: true) {
            catalog = model.tools.compactMap(CatalogItem.init)
        }
    }

    private func tile(_ tool: CatalogItem) -> some View {
        let selected = pinned.contains(tool.id)
        let title = toolLabel(tool.id)
        return Button { model.tool(tool.id) } label: {
            VStack(alignment: .leading, spacing: 9) {
                Text(title).font(.headline).padding(.trailing, 26).foregroundStyle(model.colors.ink)
                Text(tool.summary).font(.callout).foregroundStyle(model.colors.sub).lineLimit(3)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .panel().contentShape(Rectangle())
        }.buttonStyle(.plain).help(tool.summary)
        .overlay(alignment: .topTrailing) {
            Button {
                var next = pinned
                if selected { next.remove(tool.id) } else { next.insert(tool.id) }
                model.stars = next.sorted()
            } label: {
                Image(systemName: selected ? "star.fill" : "star")
                    .foregroundStyle(selected ? model.colors.accent : model.colors.sub)
                    .frame(width: 34, height: 34).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(12).accessibilityLabel((selected ? "Unstar " : "Star ") + title)
        }
    }
}

private struct ToolInputError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

// Preserve the MCP schema's JSON types, including numeric anyOf choices.
private struct ToolField: Identifiable {
    let id: String
    let spec: Schema
    let required: Bool
    var title: String { toolLabel(id) }
    var options: [String] {
        if let items = spec["enum"] as? [String] { return items }
        if let variants = spec["anyOf"] as? [Schema] {
            return variants.compactMap { ($0["const"] as? NSNumber)?.stringValue }
        }
        if spec["type"] as? String == "boolean" { return ["true","false"] }
        return []
    }
    var variants: [Schema] { (spec["oneOf"] as? [Schema] ?? []).compactMap { $0["properties"] as? Schema } }
    var variantNames: [String] { variants.compactMap { ($0["field"] as? Schema)?["const"] as? String } }
    func variant(_ name: String) -> ToolField? {
        let found = variants.first { ($0["field"] as? Schema)?["const"] as? String == name }
        guard let value = found?["value"] as? Schema else { return nil }
        return ToolField(id: "value", spec: value, required: true)
    }
    var hint: String {
        if let min = spec["minimum"], let max = spec["maximum"] { return "\(min)–\(max)" }
        if id == "expected" { return "64 hexadecimal characters" }
        if id == "package" { return "com.example.app" }
        return title
    }

    func parse(_ raw: String) throws -> Any {
        guard !raw.isEmpty else { throw ToolInputError("Enter \(title.lowercased()).") }
        if !options.isEmpty && !options.contains(raw) { throw ToolInputError("Choose a valid \(title.lowercased()).") }
        let kind = spec["type"] as? String
        if kind == "boolean" { return raw == "true" }
        if kind == "integer" || kind == "number" || spec["anyOf"] != nil {
            guard let number = Double(raw), number.isFinite,
                  number >= (spec["minimum"] as? NSNumber)?.doubleValue ?? -.infinity,
                  number <= (spec["maximum"] as? NSNumber)?.doubleValue ?? .infinity else {
                throw ToolInputError("\(title) must be in the range \(hint).")
            }
            if kind == "integer" {
                guard let n = Int(raw) else { throw ToolInputError("\(title) must be a whole number.") }
                return n
            }
            return number
        }
        if let max = spec["maxLength"] as? Int, raw.count > max {
            throw ToolInputError("Use at most \(max) characters for \(title.lowercased()).")
        }
        if let pattern = spec["pattern"] as? String, raw.range(of: pattern, options: .regularExpression) == nil {
            let hints = ["text":"Use letters, digits, spaces and simple punctuation.",
                         "package":"Enter a full Android package name.", "name":"Use up to 41 letters, numbers, spaces, dashes, dots or underscores.",
                         "expected":"Enter 64 hexadecimal characters.", "versionCode":"Use 1 to 20 digits."]
            throw ToolInputError(hints[id] ?? "Check the \(title.lowercased()) filename.")
        }
        return raw
    }
}

struct ToolForm: View {
    let name: String
    let defaults: [String: Any]
    @EnvironmentObject var model: Dashboard
    @Environment(\.dismiss) private var dismiss
    @State private var values: [String: String] = [:]
    @State private var graphics = ""
    @State private var sequence: [String] = []
    @State private var key = ""
    @State private var files: [String] = []
    @State private var running = false
    @State private var confirmation = false
    @State private var pending: Schema = [:]
    @State private var error = ""
    @State private var result = ""
    @State private var image: NSImage?

    private var tool: Schema? { model.tools.first { $0["name"] as? String == "avo_" + name } }
    private var title: String { toolLabel(name) }
    private var fields: [ToolField] {
        let schema = tool?["inputSchema"] as? Schema
        let required = schema?["required"] as? [String] ?? []
        let props = schema?["properties"] as? [String: Schema] ?? [:]
        let order = ["package", "display", "x", "y", "toX", "toY", "ms", "before", "after"]
        let keys = order.filter { props[$0] != nil } + props.keys.filter { !order.contains($0) }.sorted()
        return keys.map { ToolField(id: $0, spec: props[$0] ?? [:], required: required.contains($0)) }
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text(title).font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.pill().keyboardShortcut(.cancelAction).disabled(running)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(tool?["description"] as? String ?? "Tool unavailable").foregroundStyle(model.colors.sub)
                        ForEach(fields) { field in control(field) }
                        HStack {
                            Button { submit() } label: {
                                Label(running ? "Running…" : "Run tool", systemImage: "play.fill")
                            }.pill(true).keyboardShortcut(.defaultAction).disabled(running || tool == nil)
                            if running { ProgressView().controlSize(.small) }
                        }
                        if !error.isEmpty {
                            Text(error).foregroundStyle(model.colors.danger).textSelection(.enabled)
                        }
                        if !result.isEmpty || image != nil { output.id("result") }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
                }.scrollIndicators(.never)
                .onChange(of: running) { if !running { proxy.scrollTo("result", anchor: .top) } }
            }
        }.padding(24).frame(width: 520, height: 544)
        .background(model.colors.bg).foregroundStyle(model.colors.ink)
        .interactiveDismissDisabled(running)
        .task(id: name) { await initialize() }
        .alert("Run \(title)?", isPresented: $confirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Apply") { execute() }
        } message: {
            Text((tool?["description"] as? String ?? "") + "\n\n" + Self.pretty(pending))
        }
    }

    private func initialize() async {
        values = [:]; sequence = []; image = nil; result = ""; error = ""
        for field in fields {
            let id = field.id
            if id == "change" {
                let initial = defaults[id] as? Schema
                graphics = initial?["field"] as? String ?? field.variantNames.first ?? ""
                if let v = initial?["value"] { values["value"] = String(describing: v) }
            } else if id == "keys" {
                sequence = defaults[id] as? [String] ?? []
            } else if let initial = defaults[id] {
                values[id] = String(describing: initial)
            } else if id == "display" {
                values[id] = String(model.display)
            } else if let v = field.spec["default"] {
                values[id] = String(describing: v)
            }
        }
        if fields.contains(where: { ["file","before","after"].contains($0.id) }) {
            let list = try? await model.call("apk_list")
            files = (list as? Schema)?["files"] as? [String] ?? []
        }
    }

    @ViewBuilder private func control(_ field: ToolField) -> some View {
        if field.id == "change" {
            Picker("Graphics setting", selection: $graphics) {
                ForEach(field.variantNames, id: \.self) { Text(toolLabel($0)) }
            }.onChange(of: graphics) { values.removeValue(forKey: "value") }
            if let value = field.variant(graphics) { simpleField(value) }
        } else if field.id == "keys" {
            let keys = (field.spec["items"] as? Schema)?["enum"] as? [String] ?? []
            let limit = field.spec["maxItems"] as? Int ?? 10
            HStack {
                Picker("Navigation key", selection: $key) {
                    Text("Choose…").tag("")
                    ForEach(keys, id: \.self) { Text($0) }
                }
                Button("Add") { sequence.append(key) }.pill().disabled(key.isEmpty || sequence.count >= limit)
            }
            if !sequence.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 136))]) {
                    ForEach(Array(sequence.enumerated()), id: \.offset) { i, token in
                        Button { sequence.remove(at: i) } label: {
                            Label("\(i + 1) · \(token)", systemImage: "xmark.circle")
                        }.buttonStyle(.plain).font(.caption).help("Remove key")
                    }
                }
            }
        } else { simpleField(field) }
    }

    private func simpleField(_ field: ToolField) -> some View {
        let id = field.id
        let input = Binding<String>(get: { values[id] ?? "" }, set: { values[id] = $0 })
        let packages = (model.machine["apps"] as? [[String]] ?? []).compactMap { $0.first }
        let suggestions = id == "package" ? packages : (["before","after","file"].contains(id) ? files : [])
        return VStack(alignment: .leading, spacing: 6) {
            Text(field.title + (field.required ? "" : " (optional)")).font(.headline)
            if !field.options.isEmpty {
                Picker(field.title, selection: input) {
                    Text(field.required ? "Choose…" : "Default").tag("")
                    ForEach(field.options, id: \.self) { Text($0) }
                }.labelsHidden().frame(maxWidth: .infinity)
            } else {
                HStack {
                    TextField(field.hint, text: input).textFieldStyle(.plain)
                        .padding(12).background(model.colors.panel, in: RoundedRectangle(cornerRadius: 14))
                        .accessibilityLabel(field.title)
                    if !suggestions.isEmpty {
                        Menu("Choose") {
                            ForEach(suggestions, id: \.self) { item in Button(item) { values[id] = item } }
                        }.fixedSize()
                    }
                }
            }
        }.disabled(running)
    }

    private func submit() {
        var args: Schema = [:]
        result = ""; error = ""; image = nil
        do {
            for field in fields {
                if field.id == "change" {
                    guard let value = field.variant(graphics) else { throw ToolInputError("Choose a graphics setting.") }
                    args["change"] = ["field":graphics, "value":try value.parse(values["value"] ?? "")]
                } else if field.id == "keys" {
                    guard !sequence.isEmpty else { throw ToolInputError("Add a key to the sequence.") }
                    args["keys"] = sequence
                } else {
                    let raw = values[field.id] ?? ""
                    if field.required || !raw.isEmpty { args[field.id] = try field.parse(raw) }
                }
            }
            pending = args
            if name.hasPrefix("set_") || name == "inherit_graphics" ||
                (name == "network" && values["action"] != "recent") { confirmation = true }
            else { execute() }
        } catch { self.error = error.localizedDescription }
    }

    private func execute() {
        guard !running else { return }
        running = true
        Task {
            defer { running = false }
            do {
                let value = try await model.call(name, pending)
                let object = value as? Schema
                if let png = object?["png"] as? String {
                    guard let data = Data(base64Encoded: png), let picture = NSImage(data: data) else {
                        throw ToolInputError("Could not decode this screenshot.")
                    }
                    image = picture
                } else if name == "checkpoint" || name == "type" {
                    model.toast(name == "checkpoint" ? "Checkpoint saved" : "Text sent")
                    dismiss()
                } else {
                    let verdict = object?["pass"].map { ($0 as? Bool).map { $0 ? "Passed" : "Failed" } ?? "Insufficient data" }
                    result = (verdict.map { $0 + "\n" } ?? "") + Self.pretty(value)
                }
                await model.refresh()
            } catch { self.error = error.localizedDescription }
        }
    }

    private static func pretty(_ value: Any) -> String {
        if let string = value as? String { return string == "ok" ? "Done" : string }
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
        else { return String(describing: value) }
        return String(decoding: data, as: UTF8.self)
    }

    private var output: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Result").font(.headline)
                Spacer()
                Button("Copy result") {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    if let image { pasteboard.writeObjects([image]) }
                    else { pasteboard.setString(result, forType: .string) }
                }.pill()
            }
            if let image {
                Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 390)
            } else {
                Text(verbatim: result).font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
        }.panel(16)
    }
}
