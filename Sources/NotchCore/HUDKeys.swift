import Foundation

/// The media keys the HUD replacement handles, decoded from an NX_SYSDEFINED event's `data1`.
public enum HUDKey: Int, Equatable {
    case soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7

    public struct Press: Equatable {
        public var key: HUDKey
        public var isDown: Bool
        public var isRepeat: Bool
    }
    /// NX key events carry the key code in the top 16 bits of `data1` and the state in bits 8–15 (0xA down, 0xB up).
    public static func decode(data1: Int) -> Press? {
        let code = (data1 & 0xFFFF_0000) >> 16
        let state = (data1 & 0xFF00) >> 8
        guard let key = HUDKey(rawValue: code), state == 0xA || state == 0xB else { return nil }
        return Press(key: key, isDown: state == 0xA, isRepeat: data1 & 0x1 == 1)
    }
    public var isBrightness: Bool { self == .brightnessUp || self == .brightnessDown }
}

public enum HUDStep {
    /// macOS moves volume and brightness in sixteenths; Shift + Option makes quarter-steps.
    public static func next(_ level: Float, up: Bool, fine: Bool) -> Float {
        let step: Float = fine ? 1.0 / 64 : 1.0 / 16
        // Snap to the grid first so repeated presses land on clean values.
        let snapped = (level / step).rounded() * step
        let target = up ? (level >= snapped - 0.0001 ? snapped + step : snapped) : (level <= snapped + 0.0001 ? snapped - step : snapped)
        return min(1, max(0, (target / step).rounded() * step))
    }
    /// Which speaker symbol fits a level.
    public static func volumeSymbol(level: Float, muted: Bool) -> String {
        if muted || level <= 0.001 { return "speaker.slash.fill" }
        switch level { case ..<0.34: return "speaker.wave.1.fill"; case ..<0.67: return "speaker.wave.2.fill"; default: return "speaker.wave.3.fill" }
    }
}
