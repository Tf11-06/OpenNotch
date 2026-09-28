import Foundation

/// The look of the sky behind the Weather module, chosen from Open-Meteo's weather code and day/night.
/// Drawn from gradients and simple shapes (no photographs), and never animated.
public struct SkyStyle: Equatable {
    public enum Kind: String { case clear, partlyCloudy, cloudy, fog, rain, snow, storm }
    public var kind: Kind
    public var isDay: Bool
    public init(code: Int, isDay: Bool) {
        self.isDay = isDay
        switch code {
        case 0, 1: kind = .clear
        case 2: kind = .partlyCloudy
        case 3: kind = .cloudy
        case 45...48: kind = .fog
        case 51...67, 80...82: kind = .rain
        case 71...77, 85...86: kind = .snow
        case 95...99: kind = .storm
        default: kind = .cloudy
        }
    }
    /// Top and bottom colors as (red, green, blue) in 0...1.
    public var gradient: (top: [Double], bottom: [Double]) {
        switch (kind, isDay) {
        case (.clear, true): return ([0.16, 0.42, 0.78], [0.46, 0.72, 0.92])
        case (.clear, false): return ([0.03, 0.05, 0.16], [0.11, 0.14, 0.32])
        case (.partlyCloudy, true): return ([0.24, 0.46, 0.74], [0.58, 0.74, 0.88])
        case (.partlyCloudy, false): return ([0.05, 0.07, 0.18], [0.16, 0.19, 0.34])
        case (.cloudy, true), (.fog, true): return ([0.42, 0.48, 0.56], [0.68, 0.72, 0.77])
        case (.cloudy, false), (.fog, false): return ([0.10, 0.12, 0.17], [0.24, 0.27, 0.33])
        case (.rain, true): return ([0.26, 0.32, 0.40], [0.44, 0.52, 0.60])
        case (.rain, false): return ([0.06, 0.08, 0.13], [0.15, 0.19, 0.26])
        case (.snow, true): return ([0.55, 0.62, 0.70], [0.82, 0.86, 0.91])
        case (.snow, false): return ([0.14, 0.17, 0.24], [0.32, 0.37, 0.46])
        case (.storm, true): return ([0.18, 0.20, 0.30], [0.34, 0.36, 0.48])
        case (.storm, false): return ([0.04, 0.04, 0.10], [0.14, 0.13, 0.24])
        }
    }
    public var hasSun: Bool { isDay && (kind == .clear || kind == .partlyCloudy) }
    public var hasStars: Bool { !isDay && (kind == .clear || kind == .partlyCloudy) }
    public var cloudCount: Int {
        switch kind { case .clear: return 0; case .partlyCloudy: return 2; case .fog: return 4; default: return 3 }
    }
    /// Diagonal streaks for rain and storms, flakes for snow.
    public var streaks: Int { kind == .rain ? 26 : (kind == .storm ? 38 : 0) }
    public var flakes: Int { kind == .snow ? 30 : 0 }
}
