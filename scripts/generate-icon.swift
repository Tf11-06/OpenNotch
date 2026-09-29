import AppKit

guard CommandLine.arguments.count == 2 else { fatalError("Provide an iconset output directory.") }
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                          isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { fatalError("Could not create icon bitmap.") }
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(pixels) / 512, y: CGFloat(pixels) / 512)
        context.cgContext.clear(CGRect(x: 0, y: 0, width: 512, height: 512))
        let mint = NSColor(calibratedRed: 0.37, green: 0.89, blue: 0.77, alpha: 1)
        let background = NSBezierPath(roundedRect: NSRect(x: 22, y: 22, width: 468, height: 468), xRadius: 108, yRadius: 108)
        NSGradient(starting: NSColor(calibratedWhite: 0.03, alpha: 1), ending: NSColor(calibratedWhite: 0.14, alpha: 1))?.draw(in: background, angle: 90)
        // A wash of the accent rising from the bottom edge.
        NSGraphicsContext.saveGraphicsState(); background.addClip()
        NSGradient(colors: [mint.withAlphaComponent(0.55), mint.withAlphaComponent(0.0)])?.draw(fromCenter: NSPoint(x: 256, y: 20), radius: 0, toCenter: NSPoint(x: 256, y: 20), radius: 330, options: [])
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.withAlphaComponent(0.14).setStroke(); background.lineWidth = 2; background.stroke()
        // The open notch: a black island with the accent line along its lower edge.
        let panel = NSBezierPath(roundedRect: NSRect(x: 76, y: 214, width: 360, height: 214), xRadius: 56, yRadius: 56)
        NSColor(calibratedWhite: 0.02, alpha: 1).setFill(); panel.fill()
        NSColor.white.withAlphaComponent(0.10).setStroke(); panel.lineWidth = 2; panel.stroke()
        // The accent line runs along the lower edge only, with rounded ends.
        let edge = NSBezierPath()
        edge.appendArc(withCenter: NSPoint(x: 132, y: 270), radius: 56, startAngle: 180, endAngle: 270)
        edge.line(to: NSPoint(x: 380, y: 214))
        edge.appendArc(withCenter: NSPoint(x: 380, y: 270), radius: 56, startAngle: 270, endAngle: 360)
        edge.lineWidth = 5; edge.lineCapStyle = .round
        mint.withAlphaComponent(0.95).setStroke(); edge.stroke()
        let camera = NSBezierPath(roundedRect: NSRect(x: 200, y: 398, width: 112, height: 22), xRadius: 11, yRadius: 11)
        NSColor(calibratedWhite: 0.10, alpha: 1).setFill(); camera.fill()
        // Three tiles, like the dashboard.
        for column in 0..<3 {
            let x = 108 + CGFloat(column) * 101
            let tile = NSBezierPath(roundedRect: NSRect(x: x, y: 246, width: 90, height: 130), xRadius: 22, yRadius: 22)
            (column == 0 ? mint.withAlphaComponent(0.28) : NSColor.white.withAlphaComponent(0.08)).setFill(); tile.fill()
            (column == 0 ? mint : NSColor.white.withAlphaComponent(0.55)).setFill()
            NSBezierPath(ovalIn: NSRect(x: x + 14, y: 330, width: 30, height: 30)).fill()
            NSColor.white.withAlphaComponent(0.85).setFill()
            NSBezierPath(roundedRect: NSRect(x: x + 14, y: 300, width: 58, height: 9), xRadius: 4.5, yRadius: 4.5).fill()
            NSColor.white.withAlphaComponent(0.4).setFill()
            NSBezierPath(roundedRect: NSRect(x: x + 14, y: 278, width: 38, height: 9), xRadius: 4.5, yRadius: 4.5).fill()
        }
        // The switcher.
        let dock = NSBezierPath(roundedRect: NSRect(x: 128, y: 104, width: 256, height: 56), xRadius: 28, yRadius: 28)
        NSColor(calibratedWhite: 0.05, alpha: 0.95).setFill(); dock.fill()
        NSColor.white.withAlphaComponent(0.14).setStroke(); dock.lineWidth = 2; dock.stroke()
        for index in 0..<5 {
            let cx = 168 + CGFloat(index) * 44
            if index == 0 {
                mint.setFill(); NSBezierPath(roundedRect: NSRect(x: cx - 19, y: 116, width: 38, height: 32), xRadius: 16, yRadius: 16).fill()
                NSColor(calibratedRed: 0.02, green: 0.15, blue: 0.12, alpha: 1).setFill(); NSBezierPath(roundedRect: NSRect(x: cx - 7, y: 126, width: 14, height: 12), xRadius: 3, yRadius: 3).fill()
            } else {
                NSColor.white.withAlphaComponent(0.5).setFill(); NSBezierPath(roundedRect: NSRect(x: cx - 7, y: 126, width: 14, height: 12), xRadius: 3, yRadius: 3).fill()
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        guard let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Could not encode icon.") }
        let suffix = scale == 2 ? "@2x" : ""
        try png.write(to: directory.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"), options: .atomic)
    }
}
