import SwiftUI
import AppKit
import UserNotifications

@main
struct BetterTorrentApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @ViewState private var model = AppModel.shared
    @AppStorage(SettingsKey.showMenuBarSpeed) private var showMenuBarSpeed = false
    @AppStorage(SettingsKey.appearance) private var appearance = "system"

    var body: some Scene {
        Window("BetterTorrent", id: "main") {
            ContentView()
                .environment(model)
                .accentTinted()
                .frame(minWidth: 720, minHeight: 420)
                .onChange(of: appearance, initial: true) { _, v in Appearance.apply(v) }
        }
        .defaultSize(width: 1100, height: 700)
        .commands { AppCommands(model: model) }

        Settings {
            SettingsView()
                .environment(model)
                .accentTinted()
        }

        MenuBarExtra(isInserted: $showMenuBarSpeed) {
            MenuBarContent().environment(model)
        } label: {
            Text("↓ \(Fmt.speed(model.dlSpeed))")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // A bare `swift run` binary starts as a background process; make it a regular app.
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            NSApp.setActivationPolicy(.accessory)
            let out = CommandLine.arguments[i + 1]
            Task { @MainActor in
                NSApp.windows.forEach { $0.orderOut(nil) }
                exit(await SnapshotRenderer.run(outDir: out))
            }
            return
        }
        if let i = CommandLine.arguments.firstIndex(of: "--ui-test") {
            NSApp.setActivationPolicy(.accessory)
            let out = i + 1 < CommandLine.arguments.count ? CommandLine.arguments[i + 1] : nil
            Task { @MainActor in
                NSApp.windows.forEach { $0.orderOut(nil) }
                exit(await UITest.run(outDir: out))
            }
            return
        }
        if CommandLine.arguments.contains("--notification-status") {
            NSApp.setActivationPolicy(.prohibited)
            Task { @MainActor in
                let s = await UNUserNotificationCenter.current().notificationSettings()
                func name(_ v: UNNotificationSetting) -> String {
                    switch v { case .enabled: "enabled"; case .disabled: "disabled"; case .notSupported: "notSupported"; @unknown default: "unknown" }
                }
                let auth: String = switch s.authorizationStatus {
                case .notDetermined: "notDetermined"; case .denied: "denied"; case .authorized: "authorized"
                case .provisional: "provisional"; case .ephemeral: "ephemeral"; @unknown default: "unknown"
                }
                print("bundle id: \(Bundle.main.bundleIdentifier ?? "none")")
                print("authorization: \(auth)")
                print("badges: \(name(s.badgeSetting))   alerts: \(name(s.alertSetting))   sounds: \(name(s.soundSetting))")
                print("dockBadge setting: \(UserDefaults.standard.object(forKey: SettingsKey.dockBadge).map { "\($0)" } ?? "unset (default on)")")
                exit(0)
            }
            return
        }
        if CommandLine.arguments.contains("--smoke-test") {
            NSApp.setActivationPolicy(.prohibited)
            Task { @MainActor in exit(await SmokeTest.run()) }
            return
        }
        NSApp.setActivationPolicy(.regular)
        Task { @MainActor in
            AppIconController.shared.start()
            AppModel.shared.start()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in AppModel.shared.handleOpen(urls) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task { @MainActor in
            await AppModel.shared.shutdown()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

struct MenuBarContent: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Text("↓ \(Fmt.speed(model.dlSpeed))   ↑ \(Fmt.speed(model.upSpeed))")
        Text(model.subtitle)
        Divider()
        Button("Pause All") { model.pauseAll() }
        Button("Resume All") { model.resumeAll() }
        Divider()
        Button("Open BetterTorrent") {
            NSApp.activate()
            NSApp.windows.first { $0.identifier?.rawValue == "main" }?.makeKeyAndOrderFront(nil)
        }
    }
}

struct AppCommands: Commands {
    let model: AppModel

    var body: some Commands {
        SidebarCommands()

        CommandGroup(replacing: .newItem) {
            Button("Add Torrent File…") { model.chooseTorrentFiles() }
                .keyboardShortcut("o")
            Button("Add Magnet Link…") { model.openAddSheet() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
        }

        CommandMenu("Torrent") {
            Button(model.selectionAllStopped ? "Resume" : "Pause") { model.toggleSelection() }
                .keyboardShortcut("p")
                .disabled(model.selection.isEmpty)
            Button("Pause All") { model.pauseAll() }
                .keyboardShortcut("p", modifiers: [.command, .option])
            Button("Resume All") { model.resumeAll() }
                .keyboardShortcut("r", modifiers: [.command, .option])
            Divider()
            Button("Show in Finder") { model.showInFinder(model.selectedTorrents) }
                .keyboardShortcut("r")
                .disabled(model.selection.isEmpty)
            Button("Copy Magnet Link") { model.copyMagnets(model.selectedTorrents) }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(model.selection.isEmpty)
            Menu("Set Category") {
                Button("None") { model.setCategory(Array(model.selection), "") }
                if !model.categories.isEmpty { Divider() }
                ForEach(model.categories, id: \.self) { c in
                    Button(c) { model.setCategory(Array(model.selection), c) }
                }
            }
            .disabled(model.selection.isEmpty)
            Divider()
            Button("Remove…") { model.requestRemove(Array(model.selection)) }
                .keyboardShortcut(.delete)
                .disabled(model.selection.isEmpty)
            Button("Remove and Delete Files…") { model.requestRemove(Array(model.selection), deleteFiles: true) }
                .keyboardShortcut(.delete, modifiers: [.command, .option])
                .disabled(model.selection.isEmpty)
            Divider()
            Button(model.showInspector ? "Hide Inspector" : "Show Inspector") { model.showInspector.toggle() }
                .keyboardShortcut("i")
        }

        CommandGroup(after: .sidebar) {
            Divider()
            ForEach(Array(LibraryFilter.allCases.prefix(5).enumerated()), id: \.element) { i, f in
                Button(f.title) { model.sidebar = .library(f) }
                    .keyboardShortcut(KeyEquivalent(Character(String(i + 1))))
            }
        }
    }
}
