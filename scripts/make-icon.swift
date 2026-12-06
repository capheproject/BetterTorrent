// Draws the BetterTorrent app icon (a cream droplet-shaped down arrow on deep green)
// and writes Resources/AppIcon.icns + Resources/AppIcon.png.
// Usage: swift scripts/make-icon.swift
import AppKit

let green = NSColor(srgbRed: 0x1F / 255.0, green: 0x5E / 255.0, blue: 0x45 / 255.0, alpha: 1)
let cream = NSColor(srgbRed: 0xF3 / 255.0, green: 0xEE / 255.0, blue: 0xDF / 255.0, alpha: 1)

/// Draws the icon on a 1024×1024 canvas (macOS icon grid: 824 pt squircle, 100 pt margin).
func drawIcon(in ctx: CGContext) {
    // Squircle with the standard soft drop shadow.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.28).cgColor)
    green.setFill()
    squircle.fill()
    ctx.restoreGState()

    // Droplet: round at the bottom, tapering to a softly rounded point at the top.
    let center = CGPoint(x: 512, y: 430), r: CGFloat = 215
    let tip = CGPoint(x: 512, y: 830)
    let d = tip.y - center.y
    let phi = acos(r / d) * 180 / .pi            // angle from straight-up to each tangent point
    let drop = NSBezierPath()
    drop.move(to: tip)
    drop.appendArc(withCenter: center, radius: r, startAngle: 90 - phi, endAngle: 90 + phi, clockwise: true)
    drop.close()
    cream.setFill()
    cream.setStroke()
    drop.lineJoinStyle = .round
    drop.lineWidth = 40                          // rounds the point
    drop.fill()
    drop.stroke()

    // Down arrow inside the droplet.
    let arrow = NSBezierPath()
    arrow.move(to: CGPoint(x: 512, y: 600))
    arrow.line(to: CGPoint(x: 512, y: 330))
    arrow.move(to: CGPoint(x: 428, y: 414))
    arrow.line(to: CGPoint(x: 512, y: 330))
    arrow.line(to: CGPoint(x: 596, y: 414))
    arrow.lineWidth = 52
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    green.setStroke()
    arrow.stroke()
}

func png(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let g = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = g
    let ctx = g.cgContext
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    drawIcon(in: ctx)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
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
