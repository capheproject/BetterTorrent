import AppKit

/// Draws the download speed onto the Dock icon: the app icon (in the current accent) with a
/// small pill along the bottom. Drawn by the app itself, so unlike a Dock badge it doesn't
/// depend on notification permission.
@MainActor
enum DockSpeedTile {
    private static var shown: String?

    /// Shows `text` on the Dock icon, or the plain icon for nil.
    static func show(_ text: String?) {
        guard text != shown, let tile = NSApp?.dockTile else { return }
        shown = text
        if let text {
            let view = (tile.contentView as? TileView) ?? TileView(frame: NSRect(origin: .zero, size: tile.size))
            view.text = text
            tile.contentView = view
        } else {
            tile.contentView = nil
        }
        tile.display()
    }

    /// Redraws after the app icon changed (accent colour).
    static func iconChanged() {
        guard let tile = NSApp?.dockTile, tile.contentView != nil else { return }
        tile.display()
    }

    final class TileView: NSView {
        var text = ""

        override func draw(_ dirtyRect: NSRect) {
            DockSpeedTile.draw(text: text, in: bounds)
        }
    }

    /// Draws the icon plus the speed pill in `rect` (also used for snapshots).
    static func draw(text: String, in rect: NSRect) {
        NSApp?.applicationIconImage?.draw(in: rect)

        let side = min(rect.width, rect.height)
        let font = NSFont.monospacedDigitSystemFont(ofSize: side * 0.2, weight: .bold)
        let label = NSAttributedString(string: "↓ " + text, attributes: [.font: font, .foregroundColor: NSColor.white])
        let size = label.size()
        let pill = NSRect(x: rect.midX - (size.width + side * 0.14) / 2, y: rect.minY + side * 0.06,
                          width: size.width + side * 0.14, height: size.height + side * 0.04)
        let path = NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = side * 0.02
        shadow.shadowOffset = NSSize(width: 0, height: -side * 0.01)
        shadow.set()
        pillColor.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        label.draw(at: NSPoint(x: pill.midX - size.width / 2, y: pill.midY - size.height / 2))
    }

    /// The accent, deep enough for white text.
    private static var pillColor: NSColor {
        let hex = AccentStore.shared.hex
        return hex == AccentPreset.defaultHex ? Accent.defaultLight
            : (NSColor(hex: hex)?.blended(withFraction: 0.2, of: .black) ?? Accent.defaultLight)
    }
}
