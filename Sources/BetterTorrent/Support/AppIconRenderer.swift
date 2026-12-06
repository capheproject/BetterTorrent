import AppKit

/// Draws the BetterTorrent icon (a cream droplet with a down arrow on a coloured squircle).
/// Used by the app, to follow the accent colour, and by scripts/make-icon for AppIcon.icns.
enum AppIconRenderer {
    static let cream = NSColor(srgbRed: 0xF3 / 255.0, green: 0xEE / 255.0, blue: 0xDF / 255.0, alpha: 1)

    /// A square image `size` pixels wide with the given tile colour.
    static func render(size: Int, tile: NSColor) -> CGImage? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let g = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = g
        g.cgContext.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
        draw(in: g.cgContext, tile: tile)
        NSGraphicsContext.restoreGraphicsState()
        return rep.cgImage
    }

    /// Draws on a 1024×1024 canvas (macOS icon grid: 824 pt squircle, 100 pt margin).
    static func draw(in ctx: CGContext, tile: NSColor) {
        let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
        let squircle = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.28).cgColor)
        tile.setFill()
        squircle.fill()
        ctx.restoreGState()

        // Droplet: round at the bottom, tapering to a softly rounded point at the top.
        let center = CGPoint(x: 512, y: 430), r: CGFloat = 215
        let tip = CGPoint(x: 512, y: 830)
        let phi = acos(r / (tip.y - center.y)) * 180 / .pi
        let drop = NSBezierPath()
        drop.move(to: tip)
        drop.appendArc(withCenter: center, radius: r, startAngle: 90 - phi, endAngle: 90 + phi, clockwise: true)
        drop.close()
        cream.setFill()
        cream.setStroke()
        drop.lineJoinStyle = .round
        drop.lineWidth = 40
        drop.fill()
        drop.stroke()

        // Down arrow inside the droplet, in the tile colour.
        let arrow = NSBezierPath()
        arrow.move(to: CGPoint(x: 512, y: 600))
        arrow.line(to: CGPoint(x: 512, y: 330))
        arrow.move(to: CGPoint(x: 428, y: 414))
        arrow.line(to: CGPoint(x: 512, y: 330))
        arrow.line(to: CGPoint(x: 596, y: 414))
        arrow.lineWidth = 52
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        tile.setStroke()
        arrow.stroke()
    }
}
