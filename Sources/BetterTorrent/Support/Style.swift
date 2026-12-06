import SwiftUI
import AppKit

enum SettingsKey {
    static let appearance = "appearance"          // "system" | "light" | "dark"
    static let showMenuBarSpeed = "showMenuBarSpeed"
    static let notifyOnFinish = "notifyOnFinish"
    static let dockBadge = "dockBadge"
    static let confirmRemove = "confirmRemove"
}

enum Appearance {
    static func apply(_ value: String) {
        NSApp?.appearance = switch value {
        case "light": NSAppearance(named: .aqua)
        case "dark": NSAppearance(named: .darkAqua)
        default: nil
        }
    }
}

private func rgb(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

extension Color {
    /// The user's accent (Settings → General), forest green by default. Reading it inside a
    /// view's body makes the view follow changes.
    @MainActor static var btAccent: Color { AccentStore.shared.color }

    /// Blue, unless the accent is itself blue (Ocean): then green, so Seeding and Downloading
    /// never look the same.
    @MainActor static var btSeeding: Color {
        if let h = Accent.hue(of: AccentStore.shared.hex), abs(h - 212) < 22 {
            return adaptiveColor(light: Accent.defaultLight, dark: Accent.defaultDark)
        }
        return adaptiveColor(light: rgb(0x2563A8), dark: rgb(0x5A9BE0))
    }

    static let btFinished = adaptiveColor(light: rgb(0x4A6B55), dark: rgb(0x8FB39A))
    static let btError = adaptiveColor(light: rgb(0xB3261E), dark: rgb(0xF2766B))
}

extension TorrentStatus {
    @MainActor var color: Color {
        switch self {
        case .downloading, .metadata: .btAccent
        case .seeding: .btSeeding
        case .finished: .btFinished
        case .error: .btError
        case .paused, .queued, .checking, .moving: .secondary
        }
    }
}

enum Fmt {
    static func bytes(_ b: Int64) -> String {
        b <= 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
    }

    static func speed(_ b: Int64) -> String {
        b <= 0 ? "0 KB/s" : ByteCountFormatter.string(fromByteCount: b, countStyle: .file) + "/s"
    }

    private static let etaFormatter: DateComponentsFormatter = {
        let f = DateComponentsFormatter()
        f.unitsStyle = .short
        f.maximumUnitCount = 1
        f.allowedUnits = [.day, .hour, .minute, .second]
        return f
    }()

    /// qBittorrent reports 8640000 for "unknown".
    static func eta(_ seconds: Int64) -> String? {
        guard seconds > 0, seconds < 8_640_000 else { return nil }
        return etaFormatter.string(from: TimeInterval(seconds)).map { "\($0) left" }
    }

    static func ratio(_ r: Double) -> String { r < 0 ? "∞" : String(format: "%.2f", r) }

    static func date(_ d: Date?) -> String {
        guard let d, d > Date(timeIntervalSince1970: 0) else { return "—" }
        return d.formatted(date: .abbreviated, time: .shortened)
    }

    static func percent(_ p: Double) -> String { "\(Int((p * 100).rounded(.down)))%" }

    /// Short speed for the Dock badge: "512K", "8.4M", "23M".
    static func compactSpeed(_ bytesPerSecond: Int64) -> String {
        let kb = Double(bytesPerSecond) / 1000
        if kb < 1000 { return "\(max(1, Int(kb.rounded())))K" }
        let mb = kb / 1000
        return mb < 10 ? String(format: "%.1fM", mb) : "\(Int(mb.rounded()))M"
    }

    /// "/Users/me/Downloads" → "~/Downloads"
    static func path(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }
}

/// The newest SwiftUI SDK declares `@State` as a macro whose plugin ships only with Xcode.
/// Using the underlying property-wrapper type through an alias builds with the Command Line Tools too.
typealias ViewState<Value> = SwiftUI.State<Value>
