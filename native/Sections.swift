import SwiftUI

private func sectionTime(_ raw: String) -> String {
    let style = Date.ISO8601FormatStyle(includingFractionalSeconds: raw.contains("."))
    guard let date = try? style.parse(raw) else { return raw }
    return date.formatted(date: .abbreviated, time: .shortened)
}

private struct SectionBadge: View {
    @EnvironmentObject var model: Dashboard
    let text: String
    let active: Bool

    var body: some View {
        HStack(spacing: 7) {
            Circle().frame(width: 7, height: 7)
            Text(text).font(.callout.weight(.medium))
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .foregroundStyle(active ? model.colors.green : model.colors.sub)
        .background(active ? model.colors.green.opacity(0.12) : model.colors.soft, in: Capsule())
    }
}

private struct SectionGlyph: View {
    @EnvironmentObject var model: Dashboard
    let symbol: String

    var body: some View {
        Image(systemName: symbol).font(.system(size: 17, weight: .medium))
            .foregroundStyle(model.colors.accent)
            .frame(width: 38, height: 38)
            .background(model.colors.soft, in: Circle())
    }
}

private struct AppEntry: Identifiable {
    let id: String
    let name: String

    init?(_ row: [String]) {
        guard row.count >= 2, !row[0].isEmpty else { return nil }
        id = row[0]
        name = row[1].isEmpty ? id : row[1]
    }
}

struct AppsPage: View {
    @EnvironmentObject var model: Dashboard
    @State private var files: [String]?
    @State private var loadError: String?
    @State private var pendingInstall: String?
    @State private var installing: String?

    private var apps: [AppEntry] {
        (model.machine["apps"] as? [[String]] ?? []).compactMap(AppEntry.init)
    }

    private func appRow(_ app: AppEntry) -> some View {
        let open = (model.machine["views"] as? [[String: Any]] ?? []).contains { $0["package"] as? String == app.id }
        let args = ["package": app.id]
        return HStack(spacing: 13) {
            AppIcon(package: app.id, size: 38)
            VStack(alignment: .leading, spacing: 4) {
                Text(app.name).font(.headline)
                Text(app.id).foregroundStyle(model.colors.sub).font(.callout).textSelection(.enabled)
            }
            Spacer()
            Menu {
                Button("Open in a Mac window") { model.window(app.id) }
                Button("Advanced app settings ↗") { AvoCLI.open("app/"+app.id) }
                Button("Recreate shortcut") { model.run { _ = try await AvoCLI.run(["shortcuts",app.id]);model.toast("Shortcut updated") } }
                Divider()
                Button("Usage and sessions") { model.tool("@status",args) }
                Button("App info") { model.tool("app_info", args) }
                Button("Frame timing") { model.tool("app_frames", args) }
                Button("Memory usage") { model.tool("app_memory", args) }
                Divider()
                Button("Graphics") { model.tool("app_graphics", args) }
                Button("Change graphics…") { model.tool("set_app_graphics", args) }
                Button("Android settings…") { model.tool("app_settings", args) }
                Divider()
                Button("Uninstall…",role:.destructive){
                    model.confirmation=ActionRequest(title:"Uninstall "+app.name+"?",message:"This removes the Android app and its data."){
                        _=try await AvoCLI.run(["uninstall",app.id]);model.toast("Uninstalled "+app.name)
                    }
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 32, height: 32)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("Controls for " + app.name).accessibilityLabel("Controls for " + app.name)
            Button(open ? "Show" : "Open") { model.launch(app.id) }.pill()
        }
        .padding(.vertical, 5)
    }

    private func fileRow(_ file: String) -> some View {
        let args = ["file": file]
        return HStack(spacing: 13) {
            SectionGlyph(symbol: "shippingbox")
            Text(file).textSelection(.enabled).lineLimit(3).truncationMode(.middle).help(file)
            Spacer()
            Menu("Inspect") {
                Button("Manifest") { model.tool("apk_manifest", args) }
                Button("Structure") { model.tool("apk_structure", args) }
                Button("Signature") { model.tool("apk_signature", args) }
                Divider()
                Button("Check file hash…") { model.tool("apk_assert_hash", args) }
                Button("Check signer…") { model.tool("apk_assert_signer", args) }
            }
            .menuStyle(.borderlessButton).fixedSize().foregroundStyle(model.colors.accent)
            Button(installing == file ? "Installing…" : "Install") { pendingInstall = file }
                .pill().disabled(installing != nil)
        }
        .padding(.vertical, 5)
    }

    private func loadLibrary() async {
        loadError = nil
        do {
            let result = try await model.call("apk_list")
            try Task.checkCancellation()
            guard let data = result as? [String: Any], let names = data["files"] as? [String] else {
                throw CocoaError(.fileReadCorruptFile)
            }
            files = names
        } catch {
            if !Task.isCancelled { loadError = error.localizedDescription }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Installed apps").font(.title3.bold())
                    Spacer()
                    Button("Install package…"){model.importPackage()}.pill().help("APK, APKM, APKS or XAPK")
                    Button("Launch by ID", systemImage: "play") { model.tool("launch") }.pill()
                }
                if apps.isEmpty { Text("No installed apps").foregroundStyle(model.colors.sub) }
                ForEach(apps) { app in
                    Divider()
                    appRow(app)
                }
            }.panel()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("APK library").font(.title3.bold())
                    Spacer()
                    Button("Compare", systemImage: "square.stack") { model.tool("apk_compare") }.pill()
                    Button("Add APK", systemImage: "plus") { model.upload() }.pill(true)
                }
                if let loadError {
                    HStack {
                        Text(loadError).foregroundStyle(model.colors.danger)
                        Button("Retry") { Task { await loadLibrary() } }.pill()
                    }
                } else if let files {
                    if files.isEmpty { Text("Add an APK to inspect or install it.").foregroundStyle(model.colors.sub) }
                    ForEach(files, id: \.self) { file in
                        Divider()
                        fileRow(file)
                    }
                } else { ProgressView().controlSize(.small) }
            }.panel()
        }
        .frame(maxWidth: 1000)
        .task(id: model.libraryRevision) { await loadLibrary() }
        .alert("Install APK?", isPresented: Binding(get: { pendingInstall != nil }, set: { if !$0 { pendingInstall = nil } }), presenting: pendingInstall) { file in
            Button("Cancel", role: .cancel) {}
            Button("Verify and install") {
                installing = file
                model.run {
                    defer { installing = nil }
                    try await model.command("install", ["file": file])
                    model.toast("Installed " + file)
                }
            }
        } message: { file in
            Text("Install \(file) on Android? Only install apps from sources you trust.")
        }
    }
}

private struct RestorePoint: Identifiable {
    let id: String
    let title: String
    let detail: String

    init?(_ fields: [String: Any]) {
        guard let key = fields["id"] as? String, !key.isEmpty else { return nil }
        id = key
        let name = fields["detail"] as? String ?? ""
        let reason = fields["reason"] as? String ?? "Checkpoint"
        title = name.isEmpty ? reason.replacingOccurrences(of: "_", with: " ").capitalized : name
        let android = fields["android"] as? String ?? "Android"
        let rooted = (fields["settings"] as? [String: Any])?["rooted"] as? Bool ?? false
        detail = sectionTime(fields["createdAt"] as? String ?? "") + " · " + android + (rooted ? " · Rooted" : "")
    }
}

struct RecoveryPage: View {
    @EnvironmentObject var model: Dashboard
    @State private var watching: Bool?
    @State private var watcherError: String?
    @State private var selected: RestorePoint?
    @State private var restoring = false

    private var points: [RestorePoint] {
        (model.machine["points"] as? [[String: Any]] ?? []).compactMap(RestorePoint.init)
    }

    private func checkWatcher() async {
        watcherError = nil
        do {
            let status = try await model.call("recovery_status")
            guard let value = (status as? [String: Any])?["watcherRunning"] as? Bool else {
                throw CocoaError(.fileReadCorruptFile)
            }
            watching = value
        } catch {
            if !Task.isCancelled { watcherError = error.localizedDescription }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Automatic recovery").font(.title3.bold())
                    Spacer()
                    if let watcherError {
                        Button("Retry") { Task { await checkWatcher() } }.pill().help(watcherError)
                    } else if let watching {
                        SectionBadge(text: watching ? "Watching" : "Inactive", active: watching)
                    } else { ProgressView().controlSize(.small) }
                }
                if let watcherError { Text(watcherError).foregroundStyle(model.colors.danger) }
                Text("Keeps 7 daily checkpoints, 5 from shutdowns and 3 from failures. Checkpoints include apps and disk data. Some shutdowns or failures may go undetected.")
                    .foregroundStyle(model.colors.sub).fixedSize(horizontal: false, vertical: true)
                Button("View details", systemImage: "list.bullet.rectangle") { model.tool("recovery_status") }.pill()
            }.panel()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Restore points").font(.title3.bold())
                    Spacer()
                    Button("Checkpoint", systemImage: "plus") {
                        let formatter = DateFormatter()
                        formatter.locale = Locale(identifier: "en_US_POSIX")
                        formatter.dateFormat = "yyyy-MM-dd HH-mm"
                        model.tool("checkpoint", ["name": "Snapshot " + formatter.string(from: Date())])
                    }.pill(true)
                }
                if points.isEmpty { Text("No restore points").foregroundStyle(model.colors.sub) }
                ForEach(points) { point in
                    Divider()
                    HStack(spacing: 13) {
                        SectionGlyph(symbol: "square.3.layers.3d")
                        VStack(alignment: .leading, spacing: 4) {
                            Text(point.title).font(.headline)
                            Text(point.detail).font(.callout).foregroundStyle(model.colors.sub)
                        }
                        Spacer()
                        Button("Restore") { selected = point }.pill().disabled(restoring)
                    }.padding(.vertical, 5)
                }
            }.panel()
        }
        .frame(maxWidth: 1000)
        .task { await checkWatcher() }
        .alert("Restore checkpoint?", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }), presenting: selected) { point in
            Button("Cancel", role: .cancel) {}
            Button("Restore", role: .destructive) {
                restoring = true
                model.run {
                    defer { restoring = false }
                    try await model.command("restore", ["id": point.id])
                    model.toast("Checkpoint restored")
                }
            }
        } message: { point in
            Text("Roll back Android apps and data to \(point.title) (\(point.detail))? Pixel Flight Deck will save the current disk before restoring.")
        }
    }
}

private struct SocketEntry {
    let event: String
    let peer: String
    let when: String

    init?(_ fields: [String: Any]) {
        guard let kind = fields["event"] as? String, let remote = fields["peer"] as? String else { return nil }
        event = kind
        peer = remote
        when = sectionTime(fields["time"] as? String ?? "")
    }
}

struct NetworkPage: View {
    @EnvironmentObject var model: Dashboard
    @Environment(\.scenePhase) private var scenePhase
    @State private var wifiTarget: Bool?
    @State private var monitoring: Bool?
    @State private var events: [SocketEntry] = []
    @State private var monitorError: String?
    @State private var changing = false
    @State private var generation = 0

    private var wifi: Bool { model.machine["wifi"] as? Bool ?? false }
    private var speed: String { model.machine["speed"] as? String ?? "full" }

    // Discard a stale poll if the user toggles the monitor or clears its history.
    private func update(_ action: String = "recent") async {
        let mutation = action != "recent"
        if mutation {
            generation += 1
            changing = true
        } else if changing { return }
        let token = generation
        defer { if mutation { changing = false } }
        do {
            if mutation { _ = try await model.call("network", ["action": action]) }
            let result = try await model.call("network", ["action": "recent"])
            guard !Task.isCancelled, generation == token else { return }
            guard let data = result as? [String: Any], let active = data["enabled"] as? Bool,
                  let records = data["events"] as? [[String: Any]] else { throw CocoaError(.fileReadCorruptFile) }
            monitoring = active
            events = records.reversed().compactMap(SocketEntry.init)
            monitorError = nil
        } catch {
            if !Task.isCancelled, generation == token { monitorError = error.localizedDescription }
        }
    }

    private var connectionSettings: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Connection settings").font(.title3.bold())
                Spacer()
                SectionBadge(text: wifi ? "Wi-Fi on" : "Wi-Fi off", active: wifi)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], alignment: .leading, spacing: 10) {
                Button("Wi-Fi", systemImage: "wifi") { wifiTarget = !wifi }.pill()
                Button("Speed · " + speed, systemImage: "speedometer") { model.tool("set_network_speed") }.pill()
                Button("Cellular", systemImage: "antenna.radiowaves.left.and.right") { model.tool("set_cellular") }.pill()
                Button("Radio", systemImage: "radio") { model.tool("set_radio") }.pill()
                Button("Signal", systemImage: "cellularbars") { model.tool("set_signal") }.pill()
            }
        }.panel()
    }

    private var monitor: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Socket monitor").font(.title3.bold())
                Spacer()
                Button("Clear events", systemImage: "arrow.counterclockwise") {
                    Task { await update("clear") }
                }.pill().disabled(changing || events.isEmpty)
                if let monitoring {
                    Button(monitoring ? "Stop" : "Start", systemImage: monitoring ? "pause.fill" : "play.fill") {
                        Task { await update(monitoring ? "off" : "on") }
                    }.pill(true).disabled(changing)
                } else if monitorError == nil { ProgressView().controlSize(.small) }
            }
            Text("Shows connection metadata from the Android VM. Brief connections may be missed. Monitoring continues until you stop it or the dashboard service restarts.")
                .foregroundStyle(model.colors.sub).fixedSize(horizontal: false, vertical: true)
            if let monitorError {
                HStack {
                    Text(monitorError).foregroundStyle(model.colors.danger)
                    Button("Retry") { Task { await update() } }.pill()
                }
            } else if events.isEmpty {
                Text("No connection events").foregroundStyle(model.colors.sub).padding(.vertical, 10)
            }
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(Array(events.enumerated()), id: \.offset) { _, row in
                    Divider()
                    HStack(spacing: 12) {
                        SectionBadge(text: row.event, active: row.event == "seen")
                        Text(row.peer).textSelection(.enabled)
                        Spacer()
                        Text(row.when).font(.callout).foregroundStyle(model.colors.sub)
                    }
                }
            }
        }.panel()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            connectionSettings
            monitor
        }
        .frame(maxWidth: 1000)
        .task(id: scenePhase) {
            guard scenePhase != .background else { return }
            while !Task.isCancelled {
                await update()
                do { try await Task.sleep(for: .seconds(monitoring == true ? 2 : 6)) } catch { return }
            }
        }
        .alert(wifiTarget == true ? "Turn Wi-Fi on?" : "Turn Wi-Fi off?", isPresented: Binding(get: { wifiTarget != nil }, set: { if !$0 { wifiTarget = nil } }), presenting: wifiTarget) { value in
            Button("Cancel", role: .cancel) {}
            Button("Apply") {
                model.run {
                    _ = try await model.call("set_wifi", ["value": value])
                    model.toast(value ? "Wi-Fi on" : "Wi-Fi off")
                }
            }
        } message: { value in
            Text(value ? "Reconnect Android to Wi-Fi." : "This may interrupt downloads and active sessions.")
        }
    }
}
