import SwiftUI
import AppKit
import UniformTypeIdentifiers
import UserNotifications

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    enum EngineState: Equatable { case starting, running, failed(String) }

    // Engine
    var engineState: EngineState = .starting
    var engineVersion = ""
    private let engine = EngineManager()
    private(set) var client: QBClient?

    // Data
    private(set) var torrents: [Torrent] = []
    private(set) var categories: [String] = []
    private(set) var dlSpeed: Int64 = 0
    private(set) var upSpeed: Int64 = 0
    private(set) var freeSpace: Int64 = 0
    private var raw: [String: [String: JSONValue]] = [:]
    private var serverRaw: [String: JSONValue] = [:]
    private var rid = 0
    private var pollTask: Task<Void, Never>?
    private var knownComplete: Set<String>?

    // UI
    var sidebar: SidebarItem? = .library(.all)
    var search = ""
    var selection: Set<String> = []
    var showInspector = false
    var addDraft: AddDraft?
    var removeRequest: RemoveRequest?
    var errorMessage: String?

    // Engine preferences (edited in Settings)
    var prefs: [String: JSONValue] = [:]
    @ObservationIgnored var pendingPrefs: [String: JSONValue] = [:]
    @ObservationIgnored var prefsSaveTask: Task<Void, Never>?

    // App-only settings
    // (Settings edits these with @AppStorage using the same keys.)
    private func flag(_ key: String, default d: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? d
    }
    var notifyOnFinish: Bool { flag(SettingsKey.notifyOnFinish, default: true) }
    var dockBadge: Bool { flag(SettingsKey.dockBadge, default: true) }
    var confirmRemove: Bool { flag(SettingsKey.confirmRemove, default: true) }

    // MARK: Lifecycle

    func start() {
        engineState = .starting
        engine.onUnexpectedExit = { [weak self] code in
            self?.pollTask?.cancel()
            self?.client = nil
            self?.engineState = .failed(EngineError.exited(code).localizedDescription)
        }
        Task {
            do {
                let conn = try await engine.start()
                let c = QBClient(baseURL: conn.baseURL, username: conn.username, password: conn.password)
                try await c.login()
                client = c
                engineVersion = (try? await c.version()) ?? ""
                engineState = .running
                rid = 0
                startPolling()
                await loadPrefs()
                markIncompleteFilesIfNeeded()
                await requestNotificationPermission()
            } catch {
                engineState = .failed(error.localizedDescription)
            }
        }
    }

    func restartEngine() {
        Task {
            await shutdown()
            start()
        }
    }

    func shutdown() async {
        pollTask?.cancel()
        if let client { try? await client.shutdown() }
        client = nil
        await engine.stop()
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func refresh() async {
        guard let client else { return }
        do {
            apply(try await client.mainData(rid: rid))
        } catch {
            // Transient errors are retried on the next tick; a dead engine is reported by EngineManager.
        }
    }

    func apply(_ d: MainData) {
        if d.full_update == true {
            raw = [:]
            serverRaw = [:]
            categories = []
        }
        rid = d.rid
        for (hash, patch) in d.torrents ?? [:] {
            raw[hash, default: [:]].merge(patch) { _, new in new }
        }
        for hash in d.torrents_removed ?? [] {
            raw[hash] = nil
            selection.remove(hash)
        }
        if let cats = d.categories {
            categories = Array(Set(categories).union(cats.keys)).sorted()
        }
        if let removed = d.categories_removed {
            categories.removeAll { removed.contains($0) }
        }
        if let s = d.server_state { serverRaw.merge(s) { _, new in new } }
        freeSpace = serverRaw["free_space_on_disk"]?.int ?? 0

        torrents = raw.map { Torrent(id: $0.key, raw: $0.value) }
            .sorted { $0.addedOn != $1.addedOn ? $0.addedOn > $1.addedOn : $0.name < $1.name }
        // Totals are the sum of the torrents' own speeds, so they always add up to the rows.
        // (The engine's dl_info_speed/up_info_speed also count protocol overhead and are sampled
        // at a different moment, so they never quite matched.)
        dlSpeed = torrents.reduce(0) { $0 + $1.dlspeed }
        upSpeed = torrents.reduce(0) { $0 + $1.upspeed }
        noticeCompletions()
        updateDockBadge()
    }

    private func noticeCompletions() {
        let done = Set(torrents.filter(\.isComplete).map(\.id))
        if let known = knownComplete, notifyOnFinish, Bundle.main.bundleIdentifier != nil {
            for t in torrents where done.contains(t.id) && !known.contains(t.id) {
                let content = UNMutableNotificationContent()
                content.title = "Download finished"
                content.body = t.displayName
                content.sound = .default
                UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: t.id, content: content, trigger: nil))
            }
        }
        knownComplete = done
    }

    /// Live download speed on the Dock icon, e.g. "8.4M". Drawn into the Dock tile by the app
    /// (DockSpeedTile) rather than as a Dock badge: macOS hides badges for apps whose
    /// notifications are off, and the speed shouldn't depend on that.
    func updateDockBadge() {
        DockSpeedTile.show(dockBadge && dlSpeed > 0 ? Fmt.compactSpeed(dlSpeed) : nil)
    }

    /// Asks once for permission to notify when downloads finish. macOS remembers the answer.
    func requestNotificationPermission() async {
        guard Bundle.main.bundleIdentifier != nil, notifyOnFinish else { return }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    // MARK: Derived

    var visibleTorrents: [Torrent] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return torrents.filter { t in
            let inScope: Bool = switch sidebar ?? .library(.all) {
            case .library(let f): f.matches(t)
            case .category(let c): t.category == c
            }
            return inScope && (q.isEmpty || t.name.lowercased().contains(q))
        }
    }

    func count(_ f: LibraryFilter) -> Int { torrents.filter { f.matches($0) }.count }

    var title: String {
        switch sidebar ?? .library(.all) {
        case .library(let f): f.title
        case .category(let c): c
        }
    }

    var subtitle: String {
        let d = count(.downloading), s = count(.seeding)
        if torrents.isEmpty { return "No torrents" }
        return "\(d) downloading · \(s) seeding"
    }

    var selectedTorrents: [Torrent] { torrents.filter { selection.contains($0.id) } }
    var singleSelection: Torrent? { selection.count == 1 ? torrents.first { selection.contains($0.id) } : nil }
    var selectionAllStopped: Bool { !selectedTorrents.isEmpty && selectedTorrents.allSatisfy(\.isStopped) }

    // MARK: Actions

    private func perform(_ op: @escaping (QBClient) async throws -> Void) {
        guard let client else { return }
        Task {
            do {
                try await op(client)
                await refresh()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func toggle(_ t: Torrent) { t.isStopped ? resume([t.id]) : pause([t.id]) }

    func toggleSelection() {
        let ids = Array(selection)
        guard !ids.isEmpty else { return }
        selectionAllStopped ? resume(ids) : pause(ids)
    }

    func pause(_ hashes: [String]) { perform { try await $0.stop(hashes) } }
    func resume(_ hashes: [String]) { perform { try await $0.start(hashes) } }
    func pauseAll() { pause(["all"]) }
    func resumeAll() { resume(["all"]) }

    func requestRemove(_ hashes: [String], deleteFiles: Bool = false) {
        guard !hashes.isEmpty else { return }
        if confirmRemove || deleteFiles {
            let names = torrents.filter { hashes.contains($0.id) }.map(\.displayName)
            removeRequest = RemoveRequest(hashes: hashes, names: names, deleteFiles: deleteFiles)
        } else {
            remove(hashes, deleteFiles: false)
        }
    }

    func remove(_ hashes: [String], deleteFiles: Bool) {
        selection.subtract(hashes)
        perform { try await $0.delete(hashes, deleteFiles: deleteFiles) }
    }

    func setCategory(_ hashes: [String], _ category: String) {
        perform { try await $0.setCategory(hashes, category: category) }
    }

    func setFilePriority(hash: String, ids: [Int], priority: Int) {
        perform { try await $0.setFilePriority(hash: hash, ids: ids, priority: priority) }
    }

    func showInFinder(_ ts: [Torrent]) {
        let urls = ts.map { t -> URL in
            let path = t.contentPath.isEmpty ? t.savePath : t.contentPath
            return URL(fileURLWithPath: path)
        }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    func copyMagnets(_ ts: [Torrent]) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ts.map(\.magnetURI).joined(separator: "\n"), forType: .string)
    }

    // MARK: Adding

    var defaultSavePath: String { prefs["save_path"]?.string ?? NSHomeDirectory() + "/Downloads" }
    var addsStoppedByDefault: Bool { (prefs["add_stopped_enabled"] ?? prefs["start_paused_enabled"])?.bool ?? false }

    func openAddSheet(files: [URL] = [], magnets: [String] = []) {
        if var d = addDraft {
            d.files += files
            if !magnets.isEmpty { d.magnets += (d.magnets.isEmpty ? "" : "\n") + magnets.joined(separator: "\n") }
            addDraft = d
        } else {
            addDraft = AddDraft(files: files, magnets: magnets.joined(separator: "\n"),
                                savePath: defaultSavePath, startNow: !addsStoppedByDefault)
        }
    }

    func chooseTorrentFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [UTType(filenameExtension: "torrent") ?? .data]
        panel.message = "Choose one or more .torrent files"
        if panel.runModal() == .OK, !panel.urls.isEmpty { openAddSheet(files: panel.urls) }
    }

    func handleOpen(_ urls: [URL]) {
        let magnets = urls.filter { $0.scheme?.lowercased() == "magnet" }.map(\.absoluteString)
        let files = urls.filter { $0.isFileURL && $0.pathExtension.lowercased() == "torrent" }
        guard !magnets.isEmpty || !files.isEmpty else { return }
        NSApp.activate()
        openAddSheet(files: files, magnets: magnets)
    }

    func submit(_ d: AddDraft) {
        let magnets = d.magnets.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        perform { try await $0.add(magnets: magnets, files: d.files, savePath: d.savePath, category: d.category, stopped: !d.startNow) }
    }
}
