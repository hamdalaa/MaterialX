import SwiftUI
import AppKit

struct MaintenancePane: View {
    let section: String
    var body: some View { MaintenanceContent(section: section).id(section) }
}

private struct PendingMaintenance {
    let title: String
    let message: String
    let args: [String]
}

private struct MaintenanceContent: View {
    @EnvironmentObject private var model: Dashboard
    let section: String
    @State private var storage = ObjectMap()
    @State private var candidate = ObjectMap()
    @State private var destination = ""
    @State private var keepOld = false
    @State private var fingerprints = ObjectMap()
    @State private var points: [ObjectMap] = []
    @State private var name = ""
    @State private var renaming: Int?
    @State private var pending: PendingMaintenance?
    @State private var busy = false
    @State private var problem = ""
    @State private var notice = ""

    private var data: ObjectMap { storage["data"] as? ObjectMap ?? [:] }
    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func bytes(_ value: Any?) -> String {
        guard let number = value as? NSNumber else { return "Unavailable" }
        return ByteCountFormatter.string(fromByteCount: number.int64Value, countStyle: .file)
    }

    private func field(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label).foregroundStyle(model.colors.sub)
            Spacer(minLength: 4)
            Text(value).multilineTextAlignment(.trailing).textSelection(.enabled)
        }
    }

    private func read() async throws {
        switch section {
        case "fingerprints":
            fingerprints = try await AvoCLI.json(["fingerprints"])
        case "android":
            points = try await AvoCLI.json(["checkpoints"])["checkpoints"] as? [ObjectMap] ?? []
            storage = try await AvoCLI.json(["storage"])
        case "storage", "googleApps":
            storage = try await AvoCLI.json(["storage"])
        default: break
        }
    }

    private func perform(_ args: [String] = []) async {
        guard !busy else { return }
        busy = true
        problem = ""
        notice = ""
        defer { busy = false }
        do {
            if !args.isEmpty {
                let result = try await AvoCLI.run(args)
                if args.prefix(2) == ["fingerprints", "touch"] {
                    let outcomes = ["recognized": "Android recognized the test finger.", "enrolled": "Android enrolled the test finger.",
                                    "notRecognized": "Android did not recognize this finger.", "nobodyAsked": "No fingerprint request is active.",
                                    "touched": "Test touch sent.", "lockedOut": "Android has locked the sensor.", "credentialRequired": "Unlock Android first."]
                    notice = outcomes[result.trimmingCharacters(in: .whitespacesAndNewlines)] ?? "Test touch sent."
                } else {
                    notice = "Changes saved."
                    name = ""
                    renaming = nil
                    candidate = [:]
                    destination = ""
                    keepOld = false
                }
                await model.refresh()
            }
            try await read()
        } catch {
            if !Task.isCancelled { problem = error.localizedDescription }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                if busy { ProgressView().controlSize(.small); Text("Working…") }
                else if !problem.isEmpty { Text(problem).foregroundStyle(model.colors.danger).textSelection(.enabled) }
                else if !notice.isEmpty { Text(notice).foregroundStyle(model.colors.green) }
                Spacer()
                if section != "about" {
                    IconButton("arrow.clockwise", "Refresh") { Task { await perform() } }
                }
            }
            switch section {
            case "storage": storageView
            case "fingerprints": fingerView
            case "android": versionView; checkpoints
            case "googleApps": googleView
            default: aboutView
            }
        }
        .font(.google(14))
        .disabled(busy)
        .task { await perform() }
        .alert(pending?.title ?? "", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), presenting: pending) { action in
            Button("Cancel", role: .cancel) {}
            Button("Continue", role: .destructive) { Task { await perform(action.args) } }
        } message: { Text($0.message) }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Inspect"
        if panel.runModal() == .OK, let path = panel.url?.path { inspect(path) }
    }

    private func inspect(_ path: String) {
        Task {
            busy = true
            problem = ""
            notice = ""
            destination = path
            candidate = [:]
            keepOld = false
            defer { busy = false }
            do { candidate = try await AvoCLI.json(["storage", "location", path]) }
            catch { problem = error.localizedDescription }
        }
    }

    private var storageView: some View {
        let volume = storage["volume"] as? ObjectMap ?? [:]
        let path = storage["path"] as? String ?? ""
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Android data").font(.google(18, .semibold))
                field("Folder", path)
                field("Volume", volume["name"] as? String ?? "—")
                field("Space used", bytes(data["allocatedBytes"]))
                field("Virtual disk", bytes(data["diskBytes"]))
                field("Free on volume", bytes(volume["freeBytes"]))
                HStack {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                    }.pill().disabled(path.isEmpty)
                    Button("Choose folder…") { chooseFolder() }.pill(true)
                    if storage["isInternal"] as? Bool == false {
                        Button("Inspect internal") { inspect("internal") }.pill()
                    }
                }
            }.panel()
            if !candidate.isEmpty { locationChoice }
        }
    }

    private var locationChoice: some View {
        let existing = candidate["existing"] as? ObjectMap
        let folder = candidate["folder"] as? String ?? destination
        let scope = existing == nil ? "move" : "existing"
        let issues = (candidate["issues"] as? [ObjectMap] ?? []).filter {
            ["all", scope].contains($0["scope"] as? String ?? "all")
        }
        let blocked = issues.contains { $0["severity"] as? String == "error" }
        let volume = candidate["volume"] as? ObjectMap ?? [:]
        return VStack(alignment: .leading, spacing: 12) {
            Text("Selected location").font(.google(18, .semibold))
            Text(folder).textSelection(.enabled)
            field("Free on volume", bytes(volume["freeBytes"]))
            ForEach(issues.indices, id: \.self) { i in
                Text(issues[i]["message"] as? String ?? "").foregroundStyle(model.colors.danger)
            }
            if candidate["isCurrent"] as? Bool == true {
                Text("Android already uses this folder.")
            } else if let existing {
                field("Existing data", existing["android"] as? String ?? "Android")
                Button("Use existing data…") {
                    pending = PendingMaintenance(title: "Switch Android data?", message: "Android will stop and use the data in \(folder). Your current data stays in its original folder. Save your open work first.", args: ["storage", "location", destination, "use", "--stop-android"])
                }.pill(true).disabled(blocked)
            } else {
                field("Data to move", bytes(candidate["moveBytes"]))
                Toggle("Keep a copy in the original folder", isOn: $keepOld)
                Button("Move Android data…") {
                    let effect = keepOld ? "The original copy will stay in place." : "Avo will remove the original data after the move."
                    let args = ["storage", "location", destination, "move", "--stop-android"] + (keepOld ? ["--keep-old"] : [])
                    pending = PendingMaintenance(title: "Move Android data?", message: "Android will stop and move its data to \(folder). \(effect) Save your open work first.", args: args)
                }.pill(true).disabled(blocked || candidate["currentAvailable"] as? Bool != true)
            }
        }.panel()
    }

    private var versionView: some View {
        VStack(alignment: .leading, spacing: 12) {
            field("Version", model.status["androidVersion"] as? String ?? data["android"] as? String ?? "—")
            field("Build", data["build"] as? String ?? "—")
            field("State", (model.status["state"] as? String ?? "Unknown").capitalized)
            Text("Use Avo’s Android settings to manage system images and choose a version for the next start.")
                .foregroundStyle(model.colors.sub)
        }.panel()
    }

    private var checkpoints: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Checkpoints").font(.google(18, .semibold))
            HStack {
                TextField("Checkpoint name (optional)", text: $name).textFieldStyle(.roundedBorder)
                Button("Create") {
                    let args = ["checkpoints", "create"] + (cleanName.isEmpty ? [] : [cleanName])
                    Task { await perform(args) }
                }.pill(true)
            }
            if points.isEmpty { Text("No checkpoints").foregroundStyle(model.colors.sub) }
            ForEach(points.indices, id: \.self) { i in
                if let id = points[i]["id"] as? String {
                    let label = points[i]["detail"] as? String ?? points[i]["reason"] as? String ?? "Checkpoint"
                    let raw = points[i]["createdAt"] as? String ?? ""
                    let date = (try? Date(raw, strategy: .iso8601))?.formatted() ?? raw
                    Divider()
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(label)
                            Text(date).foregroundStyle(model.colors.sub)
                        }
                        Spacer()
                        Button("Restore") {
                            pending = PendingMaintenance(title: "Restore checkpoint?", message: "Roll Android apps and data back to \(label) from \(date)? Avo saves the current disk first.", args: ["checkpoints", "restore", id])
                        }.pill()
                        IconButton("trash", "Delete checkpoint") {
                            pending = PendingMaintenance(title: "Delete checkpoint?", message: "Permanently delete \(label) from \(date)? You will lose this restore point.", args: ["checkpoints", "delete", id])
                        }
                    }
                }
            }
        }.panel()
    }

    private var googleView: some View {
        let installed = data["googleApps"] as? Bool
        return VStack(alignment: .leading, spacing: 12) {
            field("Google apps", installed.map { $0 ? "Installed" : "Not installed" } ?? "Unknown")
            field("Android", data["android"] as? String ?? "—")
            Text("Avo checks package compatibility with your Android version. Use Google Apps in Avo to choose a package or manage an existing installation.").foregroundStyle(model.colors.sub)
        }.panel()
    }

    private var aboutView: some View {
        let avo = Bundle(url: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Avo.app"))
        return VStack(alignment: .leading, spacing: 12) {
            field("Pixel Flight Deck", Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
            field("Avo", avo?.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
            field("Android", model.status["androidVersion"] as? String ?? "—")
            field("MCP tools", String(model.tools.count))
            Button("Check for updates in Avo ↗"){AvoCLI.open("check-for-updates")}.pill()
            Text("Pixel Flight Deck is an independent native controller for Avo. Google Sans Flex is licensed under the SIL Open Font License.").foregroundStyle(model.colors.sub)
        }.panel()
    }

    private var fingerView: some View {
        let fingers = fingerprints["fingers"] as? [ObjectMap] ?? []
        let availability = fingerprints["availability"] as? String
        let editable = availability != nil && availability != "unsupported"
        let ready = availability == "ready" && fingerprints["lockout"] as? String == "none" && fingerprints["credentialRequired"] as? Bool == false
        let descriptions = ["ready": "Virtual sensor available", "unsupported": "This image has no supported virtual sensor.", "androidStopped": "Start Android to use the virtual sensor.", "noScreenLock": "Set a PIN, pattern or password in Android before enrolling a test finger."]
        return VStack(alignment: .leading, spacing: 14) {
            Text(descriptions[availability ?? ""] ?? "Checking virtual sensor…").font(.google(16, .medium))
            Text("Avo uses named test fingers without collecting biometric data. To enroll one, start fingerprint setup in Android Settings, then select Touch here.").foregroundStyle(model.colors.sub)
            if availability == "ready" && !ready { Text("Unlock Android with its screen lock before testing.").foregroundStyle(model.colors.danger) }
            HStack {
                TextField("Test finger name", text: $name).textFieldStyle(.roundedBorder)
                if renaming != nil {
                    Button("Cancel") { name = ""; renaming = nil }.pill()
                }
                Button(renaming == nil ? "Add" : "Rename") {
                    let args = renaming.map { ["fingerprints", "rename", String($0), cleanName] } ?? ["fingerprints", "add", cleanName]
                    Task { await perform(args) }
                }.pill(true).disabled(!editable || cleanName.isEmpty || (renaming == nil && fingers.count >= 10))
            }
            ForEach(fingers.indices, id: \.self) { i in
                if let id = fingers[i]["id"] as? Int, let label = fingers[i]["name"] as? String {
                    Divider()
                    HStack {
                        Image(systemName: "touchid").font(.title2)
                        VStack(alignment: .leading) {
                            Text(label)
                            Text(fingers[i]["enrolled"] as? Bool == true ? "Enrolled in Android" : "Avo only").foregroundStyle(model.colors.sub)
                        }
                        Spacer()
                        Button("Touch") { Task { await perform(["fingerprints", "touch", String(id)]) } }.pill().disabled(!ready)
                        IconButton("pencil", "Rename finger") { name = label; renaming = id }.disabled(!editable)
                        IconButton("trash", "Remove finger") {
                            pending = PendingMaintenance(title: "Remove test finger?", message: "Android will forget \(label). Apps and the lock screen will no longer accept it.", args: ["fingerprints", "remove", String(id)])
                        }.disabled(!editable)
                    }
                }
            }
        }.panel()
    }
}
