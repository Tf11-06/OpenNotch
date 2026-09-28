import SwiftUI
import NotchCore

/// OpenNotch's visual identity. One accent (Mint by default, chosen in Settings) for selection, active modes and primary actions;
/// semantic colors (green working, orange attention, red error) stay separate. Numerals use SF Pro
/// Rounded. Controls are capsules or circles, tiles 12 pt, panes 16 pt. The panel itself stays true
/// black so it melts into the camera housing.
enum Theme {
    /// Chosen in Settings, General, Appearance; the Store keeps it in sync with the preferences.
    nonisolated(unsafe) static var palette = AccentPalette.mint
    static var accent: Color { palette.color }
    /// Text and glyphs drawn on an accent fill (a dark shade of the accent, readable on it).
    static var onAccent: Color { palette.onColor }
    /// Pomodoro breaks: a calm blue, so a break never reads as the (accent-colored) work phase.
    static let breakTint = Color(red: 0.55, green: 0.75, blue: 1.0)
    static let tile = Color.white.opacity(0.055)
    static let hairline = Color.white.opacity(0.07)
    static let tileRadius: CGFloat = 12
    static let paneRadius: CGFloat = 16
    static func numerals(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight, design: .rounded).monospacedDigit() }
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
