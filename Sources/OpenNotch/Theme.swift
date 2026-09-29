import SwiftUI
import NotchCore

/// OpenNotch's visual identity. One accent (Mint by default, chosen in Settings) for selection, active modes and primary actions;
/// semantic colors (green working, orange attention, red error) stay separate. Type is SF Pro throughout (tabular numerals). Controls are capsules or circles, tiles 12 pt, panes 16 pt. The panel itself stays true
/// black so it melts into the camera housing.
enum Theme {
    /// Chosen in Settings, General, Appearance; the Store keeps it in sync with the preferences.
    nonisolated(unsafe) static var palette = AccentPalette.mint
    /// A color from the custom picker, which replaces the palette while set.
    nonisolated(unsafe) static var custom: (accent: Color, ink: Color)?
    static var accent: Color { custom?.accent ?? palette.color }
    /// Text and glyphs drawn on an accent fill (a dark shade of the accent, readable on it).
    static var onAccent: Color { custom?.ink ?? palette.onColor }
    /// Applies the saved accent choice: one of the five palettes, or the custom color.
    static func apply(accent: String?, custom hex: String?) {
        palette = AccentPalette(preference: accent)
        custom = accent == "custom" ? hex.flatMap(customAccent(hex:)) : nil
    }
    /// The chosen color, plus a dark shade of the same hue for text on it (or white on a dark color).
    static func customAccent(hex: String) -> (accent: Color, ink: Color)? {
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255, g = Double((value >> 8) & 0xFF) / 255, b = Double(value & 0xFF) / 255
        let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let ink = luma > 0.5 ? Color(red: r * 0.12, green: g * 0.12, blue: b * 0.12) : Color.white
        return (Color(red: r, green: g, blue: b), ink)
    }
    static func hex(_ color: NSColor) -> String {
        let c = color.usingColorSpace(.sRGB) ?? color
        return String(format: "%02X%02X%02X", Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
    }
    /// Pomodoro breaks: a calm blue, so a break never reads as the (accent-colored) work phase.
    static let breakTint = Color(red: 0.55, green: 0.75, blue: 1.0)
    static let tile = Color.white.opacity(0.055)
    static let hairline = Color.white.opacity(0.07)
    static let tileRadius: CGFloat = 14
    static let paneRadius: CGFloat = 16
    static func numerals(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight).monospacedDigit() }
}

extension View {
    /// Standard tile: soft fill with a hairline edge.
    func themeTile(radius: CGFloat = Theme.tileRadius, fill: Color = Theme.tile) -> some View {
        background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.5))
    }
}

/// The five accent choices. Each is bright enough to read on true black and pairs with a dark ink for
/// text on accent fills. Red and green stay reserved for status; Amber is close to the orange used for
/// "needs attention", which is acceptable because attention states also carry an icon or label.
enum AccentPalette: String, CaseIterable, Identifiable {
    case mint, sky, rose, amber, lavender
    var id: String { rawValue }
    var title: String { loc(rawValue.capitalized) }
    var color: Color {
        switch self {
        case .mint: return Color(red: 0.37, green: 0.89, blue: 0.77)
        case .sky: return Color(red: 0.42, green: 0.73, blue: 1.0)
        case .rose: return Color(red: 1.0, green: 0.50, blue: 0.66)
        case .amber: return Color(red: 0.92, green: 0.60, blue: 0.0) // #EA9900, from Tai's wallpaper
        case .lavender: return Color(red: 0.72, green: 0.64, blue: 1.0)
        }
    }
    var onColor: Color {
        switch self {
        case .mint: return Color(red: 0.02, green: 0.15, blue: 0.12)
        case .sky: return Color(red: 0.02, green: 0.09, blue: 0.20)
        case .rose: return Color(red: 0.22, green: 0.03, blue: 0.09)
        case .amber: return Color(red: 0.20, green: 0.10, blue: 0.0)
        case .lavender: return Color(red: 0.10, green: 0.06, blue: 0.24)
        }
    }
    init(preference: String?) { self = preference == "citrus" ? .amber : preference.flatMap(AccentPalette.init(rawValue:)) ?? .mint }
}
