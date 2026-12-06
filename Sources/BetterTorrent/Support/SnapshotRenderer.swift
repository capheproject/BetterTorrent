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
            ("1500x950", [CGSize(width: 1500, height: 950)]),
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
        let root = ContentView().environment(model).tint(.btAccent).frame(minWidth: 720, minHeight: 420)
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
