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
    static func hasNotch(_ screen: NSScreen) -> Bool { screen.auxiliaryTopLeftArea != nil && screen.auxiliaryTopRightArea != nil }
}
