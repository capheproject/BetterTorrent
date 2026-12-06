// Writes Resources/AppIcon.icns + Resources/AppIcon.png with the default accent, using the
// app's own AppIconRenderer.
// Usage:
//   swiftc -o /tmp/make-icon scripts/make-icon/main.swift \
//     Sources/BetterTorrent/Support/AppIconRenderer.swift && /tmp/make-icon .
import AppKit

let tile = NSColor(srgbRed: 0x1F / 255.0, green: 0x5E / 255.0, blue: 0x45 / 255.0, alpha: 1)

func png(size: Int) -> Data {
    NSBitmapImageRep(cgImage: AppIconRenderer.render(size: size, tile: tile)!).representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconset = fm.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try png(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try png(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let resources = root.appendingPathComponent("Resources")
try png(size: 1024).write(to: resources.appendingPathComponent("AppIcon.png"))
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", resources.appendingPathComponent("AppIcon.icns").path]
try p.run()
p.waitUntilExit()
print(p.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns and AppIcon.png" : "iconutil failed")
