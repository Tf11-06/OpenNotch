import Foundation

/// Where the notch sits on a display without a camera notch (a real notch is fixed to the camera housing).
public enum NotchPlacement {
    public static let defaultPillWidth = 180.0
    public static let pillWidths = 120.0...260.0
    /// The widest the open notch gets, so a nudged notch always stays fully on screen.
    public static let widestSurface = NotchLayout.maxDashboardWidth

    public static func pillWidth(_ saved: Double?) -> Double {
        guard let saved, saved.isFinite else { return defaultPillWidth }
        return min(pillWidths.upperBound, max(pillWidths.lowerBound, saved))
    }
    /// Horizontal nudge in points, limited so even the widest open surface stays on the display.
    public static func offsetX(_ saved: Double?, screenWidth: Double) -> Double {
        guard let saved, saved.isFinite else { return 0 }
        let room = max(0, (screenWidth - widestSurface) / 2)
        return min(room, max(-room, saved))
    }
    /// The largest nudge a display allows (for the Settings slider).
    public static func maxOffset(screenWidth: Double) -> Double { max(0, ((screenWidth - widestSurface) / 2).rounded(.down)) }
}
