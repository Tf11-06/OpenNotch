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
        let background = NSBezierPath(roundedRect: NSRect(x: 22, y: 22, width: 468, height: 468), xRadius: 108, yRadius: 108)
        NSGradient(starting: NSColor(calibratedRed: 0.27, green: 0.33, blue: 0.77, alpha: 1),
                   ending: NSColor(calibratedRed: 0.62, green: 0.68, blue: 0.98, alpha: 1))?.draw(in: background, angle: 75)
        let panel = NSBezierPath(roundedRect: NSRect(x: 82, y: 172, width: 348, height: 252), xRadius: 52, yRadius: 52)
        NSColor(calibratedWhite: 0.035, alpha: 1).setFill(); panel.fill()
        NSColor.white.withAlphaComponent(0.22).setStroke(); panel.lineWidth = 3; panel.stroke()
        let camera = NSBezierPath(roundedRect: NSRect(x: 178, y: 386, width: 156, height: 78), xRadius: 23, yRadius: 23)
        NSColor(calibratedWhite: 0.035, alpha: 1).setFill(); camera.fill()
        NSColor.white.withAlphaComponent(0.78).setFill()
        for column in 0..<3 {
            NSBezierPath(roundedRect: NSRect(x: 124 + CGFloat(column) * 96, y: 270, width: 70, height: 10), xRadius: 5, yRadius: 5).fill()
            NSBezierPath(roundedRect: NSRect(x: 124 + CGFloat(column) * 96, y: 238, width: 48, height: 10), xRadius: 5, yRadius: 5).fill()
        }
        let dock = NSBezierPath(roundedRect: NSRect(x: 140, y: 106, width: 232, height: 42), xRadius: 21, yRadius: 21)
        NSColor(calibratedWhite: 0.06, alpha: 0.9).setFill(); dock.fill()
        for column in 0..<4 {
            NSColor.white.withAlphaComponent(column == 0 ? 1 : 0.5).setFill()
            NSBezierPath(roundedRect: NSRect(x: 167 + CGFloat(column) * 52, y: 119, width: 16, height: 16), xRadius: 4, yRadius: 4).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        guard let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Could not encode icon.") }
        let suffix = scale == 2 ? "@2x" : ""
        try png.write(to: directory.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"), options: .atomic)
    }
}
