import SwiftUI
import AppKit

/// A soft wash of the artwork's colors, used behind the player and the dashboard's Now Playing tile. The
/// artwork is shrunk to a few pixels once and stretched with smooth interpolation, so there is no blur filter to
/// re-render while the notch is open.
struct AmbientArtwork: View {
    let image: NSImage?
    var opacity = 0.34
    var body: some View {
        if let small = AmbientCache.tiny(image) {
            Image(nsImage: small).resizable().interpolation(.high).saturation(1.25).opacity(opacity)
        }
    }
}

@MainActor
enum AmbientCache {
    private static var lastSource: NSImage?
    private static var lastTiny: NSImage?
    static func tiny(_ source: NSImage?) -> NSImage? {
        guard let source else { return nil }
        if source === lastSource { return lastTiny }
        let side = 6
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        source.draw(in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        let tiny = NSImage(size: NSSize(width: side, height: side))
        tiny.addRepresentation(rep)
        lastSource = source; lastTiny = tiny
        return tiny
    }
}
