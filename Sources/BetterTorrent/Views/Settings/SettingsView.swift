import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }
            DownloadSettings().tabItem { Label("Downloads", systemImage: "arrow.down.circle") }
            SpeedSettings().tabItem { Label("Speed", systemImage: "gauge.with.dots.needle.33percent") }
            NetworkSettings().tabItem { Label("Network", systemImage: "network") }
            AdvancedSettings().tabItem { Label("Advanced", systemImage: "slider.horizontal.3") }
        }
        .frame(width: 560)
        .task { await model.loadPrefs() }
    }
}

/// Shown on tabs that edit engine settings while the engine is not reachable.
struct EngineGate<Content: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder var content: Content

    var body: some View {
        if model.engineState == .running, !model.prefs.isEmpty {
            content
        } else {
            ContentUnavailableView("Engine not running", systemImage: "bolt.horizontal.circle",
                                   description: Text("These settings are stored by the engine and can be changed once it is running."))
                .frame(height: 260)
        }
    }
}
