import Foundation

/// How the open notch's surface looks: solid black with an accent tint at the bottom, or glass.
public struct SurfaceAppearance: Equatable {
    public var glass: Bool
    /// Glass only: how much black sits behind the glass (1 is nearly solid, lower shows more of the desktop).
    public var depth: Double
    /// Accent tint at the very bottom edge, 0...0.3.
    public var tint: Double
    /// How far up from the bottom the surface starts to fade, as a share of its height, 0.1...1.
    public var reach: Double
    /// How see-through the bottom edge gets, 0 (opaque) ... 1 (clear).
    public var clear: Double

    public static let depthRange = 0.3...1.0, tintRange = 0.0...0.3, reachRange = 0.05...1.0, clearRange = 0.0...1.0
    /// The original surface: opaque black, with a faint accent glow over the last 8% of its height.
    public static let standard = SurfaceAppearance(glass: false, depth: 0.7, tint: 0.10, reach: 0.08, clear: 0)

    public init(glass: Bool, depth: Double, tint: Double, reach: Double, clear: Double) {
        self.glass = glass
        self.depth = Self.clamp(depth, Self.depthRange); self.tint = Self.clamp(tint, Self.tintRange)
        self.reach = Self.clamp(reach, Self.reachRange); self.clear = Self.clamp(clear, Self.clearRange)
    }
    public init(_ preferences: Preferences) {
        let base = Self.standard
        self.init(glass: preferences.surfaceGlass ?? false, depth: preferences.glassDepth ?? base.depth,
                  tint: preferences.surfaceTint ?? base.tint, reach: preferences.surfaceReach ?? base.reach, clear: preferences.surfaceClear ?? base.clear)
    }
    static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : range.lowerBound
    }

    /// One gradient stop: an opacity at a place (0 top ... 1 bottom).
    public struct Stop: Equatable { public var opacity: Double; public var location: Double }
    /// The black itself: full strength down to where the fade starts, then thinning to (1 - clear) at the bottom
    /// edge. In glass mode it is scaled by depth, so the glass behind it shows through.
    public var blackStops: [Stop] {
        let top = glass ? depth : 1
        return [Stop(opacity: top, location: 0), Stop(opacity: top, location: 1 - reach), Stop(opacity: top * (1 - clear), location: 1)]
    }
    /// The accent glow: none until the fade starts, then growing to `tint` at the bottom edge.
    public var tintStops: [Stop] {
        [Stop(opacity: 0, location: 0), Stop(opacity: 0, location: 1 - reach), Stop(opacity: tint, location: 1)]
    }
}
