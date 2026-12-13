import SwiftUI
import AppKit

/// `BetterTorrent --snapshot <folder>` renders the main window offscreen with sample torrents
/// (light and dark, with and without the Inspector) and saves PNGs. Used to check layout
/// without a running engine.
@MainActor
enum SnapshotRenderer {
    static let metadataHash = "63ec4465f115e2df54ad8da8450411e7cf1ee62b"
    static let downloadingHash = "aa11bb22cc33dd44ee55ff66aa77bb88cc99dd00"

    static func run(outDir: String) async -> Int32 {
        let out = URL(fileURLWithPath: outDir, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let model = AppModel.shared
        AccentStore.shared.preview(AccentPreset.defaultHex)   // the saved choice must not change the shots
        loadSample(into: model)

        let scenarios: [(String, Bool, Set<String>)] = [
            ("list", false, []),
            ("inspector-metadata", true, [metadataHash]),
            ("inspector-downloading", true, [downloadingHash]),
        ]
        var failures = 0
        for dark in [false, true] {
            for (name, inspector, selection) in scenarios {
                model.showInspector = inspector
                model.selection = selection
                let file = out.appendingPathComponent("\(name)-\(dark ? "dark" : "light").png")
                failures += await render(model: model, dark: dark, sizes: [CGSize(width: 1100, height: 640)], to: file)
            }
        }

        // Sizes are the window's real limits: 720×420 of content plus the 52pt toolbar, up to
        // what fits the screen. The window is resizable, so the Inspector (with the metadata-less torrent, the case
        // that used to break) must fit every size, and must follow live resizes.
        model.showInspector = true
        model.selection = [metadataHash]
        let sizes: [(String, [CGSize])] = [
            ("min-720x472", [CGSize(width: 720, height: 472)]),
            ("900x520", [CGSize(width: 900, height: 520)]),
            ("1400x900", [CGSize(width: 1400, height: 900)]),
            ("resize-1400x900-to-720x472", [CGSize(width: 1400, height: 900), CGSize(width: 720, height: 472)]),
            ("resize-720x472-to-1000x800", [CGSize(width: 720, height: 472), CGSize(width: 1000, height: 800)]),
        ]
        for inspector in [true, false] {
            model.showInspector = inspector
            for (name, steps) in sizes {
                let file = out.appendingPathComponent("size-\(name)\(inspector ? "" : "-no-inspector").png")
                failures += await render(model: model, dark: true, sizes: steps, to: file)
            }
        }
        // Showcase shots (README, posts): a busy, realistic library of freely licensed torrents.
        loadShowcase(into: model)
        model.showInspector = true
        model.selection = [showcaseSelected]
        for dark in [true, false] {
            let file = out.appendingPathComponent("showcase-\(dark ? "dark" : "light").png")
            failures += await render(model: model, dark: dark, sizes: [CGSize(width: 1320, height: 660)], to: file)
        }

        // Accent colours: the showcase in a few presets (Ocean also checks Seeding turns green),
        // and the app icon in every preset.
        for (name, hex, dark) in [("ocean", "#3478F6", false), ("bloom", "#E8546A", true), ("sun", "#E0A82E", false),
                                  ("graphite", "#7D7D85", true)] {
            AccentStore.shared.preview(hex)
            let file = out.appendingPathComponent("accent-\(name)-\(dark ? "dark" : "light").png")
            failures += await render(model: model, dark: dark, sizes: [CGSize(width: 1320, height: 660)], to: file)
        }
        AccentStore.shared.preview(AccentPreset.defaultHex)
        writeIconSheet(to: out.appendingPathComponent("accent-icons.png"))
        writeDockTiles(to: out.appendingPathComponent("dock-speed.png"))

        print(failures == 0 ? "All sizes fit." : "\(failures) size(s) did not fit.")
        return failures == 0 ? 0 : 1
        return 0
    }

    /// Opens the window at sizes[0], then resizes it through the rest, and saves the last state.
    /// Returns 1 if the window or its captured content ended up a different size than asked.
    private static func render(model: AppModel, dark: Bool, sizes: [CGSize], to file: URL) async -> Int {
        let first = sizes[0]
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: first),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let root = ContentView().environment(model).accentTinted().frame(minWidth: 720, minHeight: 420)
        let host = NSHostingView(rootView: root)
        host.sceneBridgingOptions = [.toolbars, .title]
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(900))
        for size in sizes.dropFirst() {
            window.setContentSize(size)
            try? await Task.sleep(for: .milliseconds(700))
        }

        let want = sizes.last!
        let frame = host.superview ?? host  // include the title bar and toolbar
        let got = frame.bounds.size
        let ok = abs(got.width - want.width) < 1 && abs(got.height - want.height) < 1
        if let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) {
            frame.cacheDisplay(in: frame.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: file)
        }
        print("\(ok ? "OK  " : "FAIL") \(file.lastPathComponent): asked \(Int(want.width))×\(Int(want.height)), got \(Int(got.width))×\(Int(got.height))")
        window.orderOut(nil)
        window.close()
        return ok ? 0 : 1
    }

    /// Every preset's app icon side by side, named underneath.
    private static func writeIconSheet(to file: URL) {
        let cell = 220, n = AccentPreset.all.count
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cell * n, pixelsHigh: cell + 40,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let g = NSGraphicsContext(bitmapImageRep: rep) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = g
        NSColor(white: 0.93, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: cell * n, height: cell + 40).fill()
        for (i, p) in AccentPreset.all.enumerated() {
            if let icon = AppIconRenderer.render(size: cell, tile: Accent.iconTile(for: p.hex)) {
                g.cgContext.draw(icon, in: CGRect(x: i * cell, y: 40, width: cell, height: cell))
            }
            let label = NSAttributedString(string: p.name, attributes: [.font: NSFont.systemFont(ofSize: 20, weight: .medium),
                                                                       .foregroundColor: NSColor.darkGray])
            label.draw(at: NSPoint(x: CGFloat(i * cell) + (CGFloat(cell) - label.size().width) / 2, y: 10))
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: file)
        print("wrote \(file.lastPathComponent)")
    }

    /// The Dock icon with the speed pill, in a few accents and speeds, at Dock size and large.
    private static func writeDockTiles(to file: URL) {
        let cases: [(String, String)] = [(AccentPreset.defaultHex, "9.5M"), ("#E8546A", "512K"), ("#3478F6", "23M"),
                                         ("#E0A82E", "1.2M")]
        let big = 256, small = 64, gap = 24
        let width = cases.count * (big + gap) + gap, height = big + small + gap * 3
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0),
              let g = NSGraphicsContext(bitmapImageRep: rep) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = g
        NSColor(white: 0.82, alpha: 1).setFill()   // roughly a light Dock
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        let original = NSApp.applicationIconImage
        for (i, (hex, speed)) in cases.enumerated() {
            AccentStore.shared.preview(hex)
            if let cg = AppIconRenderer.render(size: 512, tile: Accent.iconTile(for: hex)) {
                NSApp.applicationIconImage = NSImage(cgImage: cg, size: NSSize(width: 512, height: 512))
            }
            let x = gap + i * (big + gap)
            DockSpeedTile.draw(text: speed, in: NSRect(x: x, y: small + gap * 2, width: big, height: big))
            DockSpeedTile.draw(text: speed, in: NSRect(x: x + (big - small) / 2, y: gap, width: small, height: small))
        }
        NSApp.applicationIconImage = original
        AccentStore.shared.preview(AccentPreset.defaultHex)
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: file)
        print("wrote \(file.lastPathComponent)")
    }

    static let showcaseSelected = "9324a203480e39c1d28e63228e5a1780d6fd788e"

    static func loadShowcaseForTests(into model: AppModel) { loadShowcase(into: model) }

    /// An incremental update like the engine sends every second: speeds and progress change.
    static func refreshShowcaseForTests(into model: AppModel) {
        let json = """
        {"rid": 2, "server_state": {"dl_info_speed": \(Int.random(in: 8_000_000...10_000_000))},
         "torrents": {"\(showcaseSelected)": {"dlspeed": \(Int.random(in: 6_000_000...8_000_000)),
                                               "progress": \(Double.random(in: 0.67...0.68))}}}
        """
        if let d = try? JSONDecoder().decode(MainData.self, from: Data(json.utf8)) { model.apply(d) }
    }

    private static func loadShowcase(into model: AppModel) {
        let now = Date().timeIntervalSince1970
        func t(_ id: String, _ name: String, _ state: String, progress: Double, size: Int64, dl: Int64 = 0, up: Int64 = 0,
               eta: Int = 8640000, ratio: Double = 0, seeds: Int = 0, swarm: Int = 0, leechs: Int = 0, cat: String = "",
               ago: Double) -> String {
            """
            "\(id)": {"name": "\(name)", "state": "\(state)", "progress": \(progress), "size": \(size),
              "completed": \(Int64(Double(size) * progress)), "dlspeed": \(dl), "upspeed": \(up), "eta": \(eta),
              "ratio": \(ratio), "num_seeds": \(seeds), "num_complete": \(swarm), "num_leechs": \(leechs),
              "num_incomplete": \(leechs * 3), "uploaded": \(Int64(Double(size) * ratio)), "category": "\(cat)",
              "save_path": "/Users/me/Downloads", "added_on": \(now - ago), "completion_on": \(progress >= 1 ? now - ago / 2 : -1)}
            """
        }
        let torrents = [
            t(showcaseSelected, "ubuntu-26.10-desktop-arm64.iso", "downloading", progress: 0.672, size: 6_227_702_579,
              dl: 7_340_032, up: 312_000, eta: 312, ratio: 0.08, seeds: 52, swarm: 1840, leechs: 9, cat: "Linux", ago: 900),
            t("092690ed103d850cd045e7060a0a2af811546655", "Sintel (2010) 4K — Blender Open Movie", "downloading",
              progress: 0.284, size: 4_617_089_843, dl: 2_202_009, up: 98_000, eta: 1505, ratio: 0.02, seeds: 31, swarm: 410,
              leechs: 6, cat: "Open Movies", ago: 1500),
            t("c0a210e3b5f5d2c7ca7bf80bdfc428cefea4c073", "debian-13.2.0-arm64-DVD-1.iso", "queuedDL", progress: 0,
              size: 3_909_091_328, cat: "Linux", ago: 2000),
            t("a026f249f40d1bfd587d223a1cfb6990c0a8ea2d", "Fedora-Workstation-Live-45-aarch64", "uploading", progress: 1,
              size: 2_576_980_378, up: 1_677_721, ratio: 2.41, swarm: 220, leechs: 4, cat: "Linux", ago: 90_000),
            t("71ac95010dab7c3d4c8c7ac25a5d59a2295686d5", "Big Buck Bunny (2008) 1080p", "uploading", progress: 1,
              size: 928_670_754, up: 412_000, ratio: 5.87, swarm: 980, leechs: 2, cat: "Open Movies", ago: 400_000),
            t("9c18ab1f98e4b6cb72e30b1080e735a310fb6108", "Apollo 11 — Mission Audio (NASA, public domain)", "uploading",
              progress: 1, size: 1_847_591_731, up: 96_000, ratio: 1.12, swarm: 64, cat: "Archives", ago: 700_000),
            t("0a5e69fcc8b7517b4397f31d95bfce295a444fc0", "Prelinger Archives — Selected Shorts", "stoppedDL", progress: 0.14,
              size: 8_912_896_000, cat: "Archives", ago: 1_200_000),
        ]
        let json = """
        {"rid": 1, "full_update": true,
         "server_state": {"dl_info_speed": 9542041, "up_info_speed": 2499721, "free_space_on_disk": 442381631488},
         "categories": {"Linux": {"name": "Linux"}, "Open Movies": {"name": "Open Movies"}, "Archives": {"name": "Archives"}},
         "torrents": {\(torrents.joined(separator: ","))}}
        """
        if let d = try? JSONDecoder().decode(MainData.self, from: Data(json.utf8)) {
            model.apply(d)
        } else {
            print("showcase data did not decode")
        }
        model.engineState = .running
    }

    private static func loadSample(into model: AppModel) {
        let now = Date().timeIntervalSince1970
        let json = """
        {"rid": 1, "full_update": true,
         "server_state": {"dl_info_speed": 9437184, "up_info_speed": 524288, "free_space_on_disk": 442381631488},
         "categories": {"Linux ISOs": {"name": "Linux ISOs"}},
         "torrents": {
          "\(metadataHash)": {"name": "\(metadataHash)", "state": "metaDL", "progress": 0, "size": 0,
            "save_path": "/Users/me/Media", "added_on": \(now)},
          "\(downloadingHash)": {"name": "ubuntu-26.10-desktop-arm64.iso", "state": "downloading", "progress": 0.67,
            "size": 6227702579, "completed": 4187593113, "dlspeed": 8808038, "upspeed": 421888, "eta": 240,
            "num_seeds": 48, "num_complete": 312, "category": "Linux ISOs", "save_path": "/Users/me/Downloads",
            "added_on": \(now - 600)},
          "bb11bb22cc33dd44ee55ff66aa77bb88cc99dd00": {"name": "Fedora-Workstation-Live-45-aarch64", "state": "uploading",
            "progress": 1, "size": 2576980378, "completed": 2576980378, "upspeed": 1677721, "ratio": 2.41,
            "save_path": "/Users/me/Downloads", "added_on": \(now - 90000)},
          "cc11bb22cc33dd44ee55ff66aa77bb88cc99dd00": {"name": "Prelinger Archives — Selected Shorts", "state": "stoppedDL",
            "progress": 0.14, "size": 8912896000, "completed": 1247805440, "save_path": "/Users/me/Downloads",
            "added_on": \(now - 200000)}
         }}
        """
        if let d = try? JSONDecoder().decode(MainData.self, from: Data(json.utf8)) {
            model.apply(d)
        }
        model.engineState = .running
    }
}
