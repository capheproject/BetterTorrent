import SwiftUI
import ServiceManagement
import UserNotifications

struct GeneralSettings: View {
    @AppStorage(SettingsKey.appearance) private var appearance = "system"
    @AppStorage(SettingsKey.showMenuBarSpeed) private var showMenuBarSpeed = false
    @AppStorage(SettingsKey.notifyOnFinish) private var notifyOnFinish = true
    @Environment(AppModel.self) private var model
    @AppStorage(SettingsKey.dockBadge) private var dockBadge = true
    @AppStorage(SettingsKey.confirmRemove) private var confirmRemove = true
    @ViewState private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @ViewState private var magnetHandler = ""
    @ViewState private var loginError: String?
    @ViewState private var notificationsBlocked = false

    var body: some View {
        Form {
            Picker("Appearance", selection: $appearance) {
                Text("System").tag("system")
                Text("Light").tag("light")
                Text("Dark").tag("dark")
            }
            .pickerStyle(.segmented)

            AccentPicker()

            Section {
                Toggle("Open BetterTorrent at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in setLaunchAtLogin(on) }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.secondary) }
                Toggle("Show speed in the menu bar", isOn: $showMenuBarSpeed)
                Toggle("Notify me when a download finishes", isOn: $notifyOnFinish)
                    .onChange(of: notifyOnFinish) { _, on in
                        if on { Task { await model.requestNotificationPermission(); await refreshNotificationsBlocked() } }
                    }
                if notifyOnFinish && notificationsBlocked {
                    HStack {
                        Text("Notifications are turned off for BetterTorrent in System Settings.")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Notification Settings") { openNotificationSettings() }
                            .controlSize(.small)
                    }
                }
                Toggle("Show download speed on the Dock icon", isOn: $dockBadge)
                    .onChange(of: dockBadge) { _, _ in model.updateDockBadge() }
                Toggle("Ask before removing a torrent", isOn: $confirmRemove)
            }

            Section {
                LabeledContent("Magnet links open with") {
                    HStack {
                        Text(magnetHandler.isEmpty ? "—" : magnetHandler).foregroundStyle(.secondary)
                        if magnetHandler != "BetterTorrent" {
                            Button("Use BetterTorrent") { makeDefaultMagnetHandler() }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: refreshMagnetHandler)
        .task { await refreshNotificationsBlocked() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await refreshNotificationsBlocked() }
        }
    }

    private func refreshNotificationsBlocked() async {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationsBlocked = settings.authorizationStatus == .denied
    }

    private func openNotificationSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") {
            NSWorkspace.shared.open(url)
        }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Couldn't change this: \(error.localizedDescription)"
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func refreshMagnetHandler() {
        if let url = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "magnet:?xt=urn:btih:0")!) {
            magnetHandler = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
    }

    private func makeDefaultMagnetHandler() {
        Task {
            try? await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpenURLsWithScheme: "magnet")
            refreshMagnetHandler()
        }
    }
}

/// Accent colour: BetterTorrent's green, BetterFinder's palette, or any colour. The app's
/// tint, status colours and icon follow it.
struct AccentPicker: View {
    var body: some View {
        let store = AccentStore.shared
        let custom = Binding<Color>(
            get: { store.pickerColor },
            set: { store.set(NSColor($0).hexString) })
        Section("Accent color") {
            HStack(spacing: 0) {
                ForEach(AccentPreset.all) { p in
                    Button { store.set(p.hex) } label: {
                        Circle()
                            .fill(Accent.color(for: p.hex))
                            .frame(width: 22, height: 22)
                            .overlay(Circle().stroke(Color.primary, lineWidth: store.hex == p.hex ? 2 : 0).padding(-3))
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(p.name)
                    .accessibilityLabel(p.name)
                    .accessibilityAddTraits(store.hex == p.hex ? .isSelected : [])
                }
            }
            .padding(.vertical, 4)
            ColorPicker("Custom color", selection: custom, supportsOpacity: false)
        }
    }
}
