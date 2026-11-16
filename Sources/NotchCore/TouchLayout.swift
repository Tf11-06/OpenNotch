import Foundation

/// What sits at the top center of a display. Only the physical camera notch can be detected today;
/// the touchscreen MacBook Pro's Dynamic Island has no documented geometry (see docs/touch-island-research.md).
public enum Cutout: Equatable {
    case physicalNotch(width: Double)
    case none

    /// `auxiliaryGap` is the space between `auxiliaryTopLeftArea` and `auxiliaryTopRightArea`, or nil when
    /// either area is missing. Behavior matches the original inline check: a gap means a notch, at least 140 pt wide.
    public static func detect(auxiliaryGap: Double?) -> Cutout {
        guard let gap = auxiliaryGap else { return .none }
        return .physicalNotch(width: gap.isFinite ? max(140, gap) : 140)
    }
    public var isPhysicalNotch: Bool { if case .physicalNotch = self { return true } else { return false } }
}

/// Sizes for touch input (EXPERIMENTAL, untested on touch hardware). Apple's guidance for macOS touch is a
/// 36 pt target, reached by growing the hit area rather than the visible control.
public enum TouchLayout {
    public static let minTarget = 36.0
    /// Hit size for a control whose visible size is `visible`; unchanged when touch mode is off.
    public static func hitSize(visible: Double, touch: Bool) -> Double { touch ? max(visible, minTarget) : visible }
    /// Horizontal pitch of the module dock icons.
    public static func dockStep(touch: Bool) -> Double { touch ? 44 : 38 }
}
