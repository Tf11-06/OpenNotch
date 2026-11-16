import AppKit
import NotchCore

/// Which displays get a notch.
enum NotchScreens {
    static func number(_ screen: NSScreen) -> Int? { (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue }
    /// Every display, or the chosen one, or (automatic) the built-in display with the camera notch, else the main one.
    static func targets(_ preferences: Preferences) -> [NSScreen] {
        if preferences.allDisplays { return NSScreen.screens }
        if let chosen = preferences.displayNumber, let screen = NSScreen.screens.first(where: { number($0) == chosen }) { return [screen] }
        return [NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main].compactMap { $0 }
    }
    /// Plain-text dump of what each display reports, for working out the geometry of new hardware (for example the
    /// touchscreen MacBook Pro's Dynamic Island, whose numbers Apple hasn't published).
    static func report() -> String {
        func rect(_ r: NSRect?) -> String { r.map { "x \($0.minX) y \($0.minY) w \($0.width) h \($0.height)" } ?? "nil" }
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        var lines = ["OpenNotch screen report", "macOS \(os)"]
        for (index, screen) in NSScreen.screens.enumerated() {
            let insets = screen.safeAreaInsets
            lines += ["", "Display \(index + 1): \(screen.localizedName)\(screen == NSScreen.main ? " (main)" : "")",
                      "  frame: \(rect(screen.frame))", "  visibleFrame: \(rect(screen.visibleFrame))",
                      "  safeAreaInsets: top \(insets.top) left \(insets.left) bottom \(insets.bottom) right \(insets.right)",
                      "  auxiliaryTopLeftArea: \(rect(screen.auxiliaryTopLeftArea))", "  auxiliaryTopRightArea: \(rect(screen.auxiliaryTopRightArea))",
                      "  backingScaleFactor: \(screen.backingScaleFactor)", "  detected: \(hasNotch(screen) ? "camera notch" : "no notch")"]
        }
        return lines.joined(separator: "\n")
    }
    static func hasNotch(_ screen: NSScreen) -> Bool { screen.auxiliaryTopLeftArea != nil && screen.auxiliaryTopRightArea != nil }
}
