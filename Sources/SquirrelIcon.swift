import AppKit

/// The Scurry mark — a simple squirrel silhouette built from a few overlapping
/// primitives (head + muzzle + ear + body) plus a fat, round-capped tail curl.
/// Authored in a 0–100, y-up design space, facing LEFT, tail curling up over the head.
enum SquirrelIcon {

    /// Fill the silhouette into the current graphics context within `rect`.
    static func draw(in rect: CGRect, color: NSColor) {
        let s = min(rect.width, rect.height) / 100
        let ox = rect.minX + (rect.width - 100 * s) / 2
        let oy = rect.minY + (rect.height - 100 * s) / 2
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> NSBezierPath {
            NSBezierPath(ovalIn: CGRect(x: ox + (cx - rx) * s, y: oy + (cy - ry) * s, width: 2 * rx * s, height: 2 * ry * s))
        }

        color.setFill()
        color.setStroke()

        // Tail — a fat round-capped curl, drawn first so the body overlaps its base.
        let tail = NSBezierPath()
        tail.move(to: P(52, 22))
        tail.curve(to: P(85, 48), controlPoint1: P(72, 20), controlPoint2: P(85, 30))
        tail.curve(to: P(64, 85), controlPoint1: P(85, 70), controlPoint2: P(82, 80))
        tail.curve(to: P(46, 78), controlPoint1: P(55, 88), controlPoint2: P(49, 84))
        tail.lineWidth = 22 * s
        tail.lineCapStyle = .round
        tail.lineJoinStyle = .round
        tail.stroke()

        // Body (egg), head (circle), muzzle (small circle pointing left).
        oval(40, 37, 19, 24).fill()
        oval(26, 70, 15, 15).fill()
        oval(13, 64, 8, 7).fill()

        // Ear (triangle on top of the head).
        let ear = NSBezierPath()
        ear.move(to: P(19, 80))
        ear.line(to: P(32, 80))
        ear.line(to: P(25, 96))
        ear.close()
        ear.fill()
    }

    // MARK: - Images

    /// Template image for the menu bar (auto-tints light/dark). Rendered @2x.
    static func menuBarImage(points: CGFloat = 18) -> NSImage {
        let img = NSImage(size: NSSize(width: points, height: points))
        if let rep = rep(pixels: Int(points * 2), color: .black, background: nil, corner: 0) {
            rep.size = NSSize(width: points, height: points)
            img.addRepresentation(rep)
        }
        img.isTemplate = true
        return img
    }

    /// A point-sized tinted image (onboarding, etc.), rendered @2x.
    static func image(size: CGFloat, color: NSColor) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size))
        if let r = rep(pixels: Int(size * 2), color: color, background: nil, corner: 0) {
            r.size = NSSize(width: size, height: size)
            img.addRepresentation(r)
        }
        return img
    }

    // MARK: - Export (for the .icns and README assets)

    static func exportIconset(to dir: String) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let bg = NSColor(srgbRed: 0.86, green: 0.45, blue: 0.16, alpha: 1.0) // warm acorn
        let specs: [(String, Int)] = [
            ("icon_16x16", 16), ("icon_16x16@2x", 32),
            ("icon_32x32", 32), ("icon_32x32@2x", 64),
            ("icon_128x128", 128), ("icon_128x128@2x", 256),
            ("icon_256x256", 256), ("icon_256x256@2x", 512),
            ("icon_512x512", 512), ("icon_512x512@2x", 1024),
        ]
        for (name, px) in specs {
            if let r = rep(pixels: px, color: .white, background: bg, corner: 0.22) {
                savePNG(r, "\(dir)/\(name).png")
            }
        }
        print("exported iconset -> \(dir)")
    }

    static func exportPreviews(to dir: String) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let bg = NSColor(srgbRed: 0.86, green: 0.45, blue: 0.16, alpha: 1.0)
        for px in [18, 22, 32, 64] {
            if let r = rep(pixels: px, color: .black, background: nil, corner: 0) {
                savePNG(r, "\(dir)/glyph-\(px).png")
            }
        }
        if let r = rep(pixels: 256, color: .white, background: bg, corner: 0.22) {
            savePNG(r, "\(dir)/logo.png")
        }
        print("exported previews -> \(dir)")
    }

    // MARK: - Rendering

    private static func rep(pixels: Int, color: NSColor, background: NSColor?, corner: CGFloat) -> NSBitmapImageRep? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = NSSize(width: pixels, height: pixels)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let full = CGRect(x: 0, y: 0, width: pixels, height: pixels)
        if let bg = background {
            let radius = CGFloat(pixels) * corner
            bg.setFill()
            NSBezierPath(roundedRect: full, xRadius: radius, yRadius: radius).fill()
        }
        let inset = CGFloat(pixels) * (background == nil ? 0.08 : 0.16)
        draw(in: full.insetBy(dx: inset, dy: inset), color: color)
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    private static func savePNG(_ rep: NSBitmapImageRep, _ path: String) {
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: URL(fileURLWithPath: path))
    }
}
