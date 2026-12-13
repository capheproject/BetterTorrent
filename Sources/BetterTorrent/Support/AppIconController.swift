import AppKit

/// Keeps the app icon in step with the accent colour (as BetterFinder does): the Dock icon
/// updates straight away, and the .app gets a matching custom icon so Finder and Launchpad show
/// it after quitting. The default accent matches the bundled AppIcon.icns, so it clears both.
@MainActor
final class AppIconController {
    static let shared = AppIconController()
    private var appliedHex: String?
    private var pending: Task<Void, Never>?

    func start() { apply(AccentStore.shared.hex) }

    /// Debounced so dragging through the colour picker doesn't rewrite the icon on every tick.
    func scheduleApply() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            apply(AccentStore.shared.hex)
        }
    }

    private func apply(_ hex: String) {
        guard hex != appliedHex else { return }
        appliedHex = hex
        let isDefault = hex == AccentPreset.defaultHex
        let image = isDefault ? nil : AppIconRenderer.render(size: 1024, tile: Accent.iconTile(for: hex))
            .map { NSImage(cgImage: $0, size: NSSize(width: 512, height: 512)) }
        NSApp.applicationIconImage = image   // nil restores the bundle's icon
        DockSpeedTile.iconChanged()

        let bundlePath = Bundle.main.bundlePath
        guard bundlePath.hasSuffix(".app"), FileManager.default.isWritableFile(atPath: bundlePath) else { return }
        NSWorkspace.shared.setIcon(image, forFile: bundlePath, options: [])
    }
}
