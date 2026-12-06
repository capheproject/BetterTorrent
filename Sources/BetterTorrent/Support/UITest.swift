import SwiftUI
import AppKit

/// `BetterTorrent --ui-test` clicks through the Inspector's tabs in an offscreen window, with
/// real mouse events, while the list keeps refreshing as it does with a live engine. Exits 1 if
/// a click doesn't switch the tab or a refresh switches it back.
@MainActor
enum UITest {
    static func run(outDir: String?) async -> Int32 {
        let model = AppModel.shared
        AccentStore.shared.preview(AccentPreset.defaultHex)
        SnapshotRenderer.loadShowcaseForTests(into: model)
        model.showInspector = true
        model.selection = [SnapshotRenderer.showcaseSelected]

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 700),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: ContentView().environment(model).accentTinted()
            .frame(minWidth: 720, minHeight: 420))
        host.sceneBridgingOptions = [.toolbars, .title]
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        try? await Task.sleep(for: .milliseconds(1000))

        var failures = 0
        func check(_ ok: Bool, _ what: String) {
            print("\(ok ? "PASS" : "FAIL")  \(what)")
            if !ok { failures += 1 }
        }

        guard let tabs = segmentedControls(in: window.contentView!.superview ?? window.contentView!)
            .first(where: { $0.segmentCount == 4 }) else {
            check(false, "found the Inspector's tab control")
            return 1
        }
        check(tabs.selectedSegment == 0, "General is selected at first")

        for (index, name) in [(1, "Files"), (2, "Peers"), (3, "Trackers"), (0, "General")] {
            click(segment: index, of: tabs, in: window)
            try? await Task.sleep(for: .milliseconds(400))
            check(tabs.selectedSegment == index, "click on \(name) selects it")
            // The live app gets an update from the engine every second; replay a few.
            for _ in 0..<3 {
                SnapshotRenderer.refreshShowcaseForTests(into: model)
                try? await Task.sleep(for: .milliseconds(300))
            }
            // The control may have been rebuilt; look it up again.
            let now = segmentedControls(in: window.contentView!.superview ?? window.contentView!)
                .first(where: { $0.segmentCount == 4 })
            check(now?.selectedSegment == index, "\(name) stays selected through refreshes")
            if let outDir {
                save(window, to: URL(fileURLWithPath: outDir).appendingPathComponent("tab-\(name.lowercased()).png"))
            }
        }

        // Selecting another torrent and coming back keeps things working.
        model.selection = ["092690ed103d850cd045e7060a0a2af811546655"]
        try? await Task.sleep(for: .milliseconds(300))
        model.selection = [SnapshotRenderer.showcaseSelected]
        try? await Task.sleep(for: .milliseconds(400))
        if let again = segmentedControls(in: window.contentView!.superview ?? window.contentView!)
            .first(where: { $0.segmentCount == 4 }) {
            click(segment: 2, of: again, in: window)
            try? await Task.sleep(for: .milliseconds(400))
            check(again.selectedSegment == 2, "tabs still respond after changing the selection")
        } else {
            check(false, "tab control present after changing the selection")
        }

        window.orderOut(nil)
        print(failures == 0 ? "\nAll checks passed." : "\n\(failures) check(s) failed.")
        return failures == 0 ? 0 : 1
    }

    private static func segmentedControls(in view: NSView) -> [NSSegmentedControl] {
        var found: [NSSegmentedControl] = []
        if let s = view as? NSSegmentedControl { found.append(s) }
        for sub in view.subviews { found += segmentedControls(in: sub) }
        return found
    }

    /// A real click (mouse down + up) in the middle of one segment.
    private static func click(segment: Int, of control: NSSegmentedControl, in window: NSWindow) {
        let width = control.bounds.width / CGFloat(control.segmentCount)
        let pointInControl = NSPoint(x: width * (CGFloat(segment) + 0.5), y: control.bounds.midY)
        let point = control.convert(pointInControl, to: nil)
        func event(_ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                               pressure: type == .leftMouseDown ? 1 : 0)
        }
        if ProcessInfo.processInfo.environment["BETTERTORRENT_UITEST_DEBUG"] != nil, let frame = window.contentView?.superview {
            let hit = frame.hitTest(frame.convert(point, from: nil))
            var chain: [String] = []
            var v: NSView? = hit
            while let cur = v, chain.count < 6 { chain.append(String(describing: type(of: cur))); v = cur.superview }
            print("  segment \(segment) at \(point) → \(chain.joined(separator: " < "))")
        }
        guard let down = event(.leftMouseDown), let up = event(.leftMouseUp) else { return }
        NSApp.postEvent(up, atStart: false)   // controls track the mouse until they see the mouse-up
        window.sendEvent(down)
    }

    private static func save(_ window: NSWindow, to file: URL) {
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: file)
    }
}
