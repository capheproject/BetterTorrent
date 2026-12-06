import SwiftUI
import AppKit
import Observation

/// The user's accent colour. Views read `Color.btAccent`, which goes through this observable
/// store, so changing the colour in Settings updates every window straight away.
@MainActor @Observable
final class AccentStore {
    static let shared = AccentStore()
    static let key = "accentHex"

    /// "default" (BetterTorrent's forest green) or "#RRGGBB".
    private(set) var hex: String

    private init() {
        hex = UserDefaults.standard.string(forKey: Self.key) ?? AccentPreset.defaultHex
    }

    /// Saves the choice and updates the app icon to match.
    func set(_ newHex: String) {
        let value = newHex == AccentPreset.defaultHex ? newHex : newHex.uppercased()
        guard value != hex else { return }
        hex = value
        UserDefaults.standard.set(value, forKey: Self.key)
        AppIconController.shared.scheduleApply()
    }

    /// Changes the colour for this run only (snapshots), without saving it.
    func preview(_ newHex: String) { hex = newHex }

    var isDefault: Bool { hex == AccentPreset.defaultHex }

    var color: Color { Accent.color(for: hex) }

    /// The colour as a plain sRGB colour, for the custom colour picker.
    var pickerColor: Color {
        isDefault ? Color(nsColor: Accent.defaultLight) : Color(nsColor: NSColor(hex: hex) ?? Accent.defaultLight)
    }
}

struct AccentPreset: Identifiable {
    let name: String
    let hex: String
    var id: String { hex }

    static let defaultHex = "default"

    /// BetterTorrent's green first, then the same palette as BetterFinder.
    static let all: [AccentPreset] = [
        .init(name: "Forest", hex: defaultHex),
        .init(name: "Bloom", hex: "#E8546A"),
        .init(name: "Tangerine", hex: "#F2884B"),
        .init(name: "Sun", hex: "#E0A82E"),
        .init(name: "Fern", hex: "#3FAE77"),
        .init(name: "Lagoon", hex: "#21A9B8"),
        .init(name: "Ocean", hex: "#3478F6"),
        .init(name: "Iris", hex: "#6E5CE6"),
        .init(name: "Orchid", hex: "#B05CD6"),
        .init(name: "Graphite", hex: "#7D7D85"),
    ]
}

enum Accent {
    static let defaultLight = NSColor(hex: "#2E7D5B")!
    static let defaultDark = NSColor(hex: "#4FB286")!
    /// The app icon's tile for the default accent (matches Resources/AppIcon.icns).
    static let defaultIconTile = NSColor(hex: "#1F5E45")!

    /// The accent for text and bars: the default green has its own light/dark pair; a custom
    /// colour is adjusted just enough to stay readable on light and dark backgrounds.
    static func color(for hex: String) -> Color {
        if hex == AccentPreset.defaultHex { return adaptiveColor(light: defaultLight, dark: defaultDark) }
        guard let base = NSColor(hex: hex) else { return adaptiveColor(light: defaultLight, dark: defaultDark) }
        // At least ~3:1 against the window background in both modes: darken on light, lift on dark,
        // only as much as needed so the colour keeps its character.
        return adaptiveColor(light: adjusted(base, toward: .black) { $0.luminance <= 0.30 },
                             dark: adjusted(base, toward: .white) { $0.luminance >= 0.16 })
    }

    private static func adjusted(_ c: NSColor, toward target: NSColor, until ok: (NSColor) -> Bool) -> NSColor {
        var fraction: CGFloat = 0
        var out = c
        while !ok(out), fraction < 0.6 {
            fraction += 0.04
            out = c.blended(withFraction: fraction, of: target) ?? c
        }
        return out
    }

    /// The icon tile: the accent, deepened so the cream droplet stands out.
    static func iconTile(for hex: String) -> NSColor {
        guard hex != AccentPreset.defaultHex, let base = NSColor(hex: hex) else { return defaultIconTile }
        return base.blended(withFraction: 0.28, of: .black) ?? base
    }

    /// Hue in degrees (0–360), or nil for greys and the default.
    static func hue(of hex: String) -> CGFloat? {
        guard hex != AccentPreset.defaultHex, let c = NSColor(hex: hex) else { return nil }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return s < 0.2 ? nil : h * 360
    }
}

func adaptiveColor(light: NSColor, dark: NSColor) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
    })
}

extension NSColor {
    convenience init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    var hexString: String {
        let c = usingColorSpace(.sRGB) ?? self
        return String(format: "#%02X%02X%02X", Int((c.redComponent * 255).rounded()),
                      Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
    }

    /// Relative luminance (0 black … 1 white).
    var luminance: CGFloat {
        let c = usingColorSpace(.sRGB) ?? self
        func lin(_ v: CGFloat) -> CGFloat { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.redComponent) + 0.7152 * lin(c.greenComponent) + 0.0722 * lin(c.blueComponent)
    }
}

/// Tints a window with the accent colour and keeps it in step when the colour changes.
struct AccentTint: ViewModifier {
    func body(content: Content) -> some View { content.tint(Color.btAccent) }
}

extension View {
    func accentTinted() -> some View { modifier(AccentTint()) }
}
