import Foundation

/// What the collapsed notch says about a calendar event: minutes until it starts, "Now" for its first five
/// minutes, then how long is left.
public enum EventCountdown: Equatable {
    case startsIn(minutes: Int)
    case now
    case left(minutes: Int)

    public static let nowWindow: TimeInterval = 5 * 60

    public static func state(start: Date, end: Date, at now: Date) -> EventCountdown {
        if now < start { return .startsIn(minutes: Int(start.timeIntervalSince(now) / 60)) }
        // A very short event stays "Now" for its whole length.
        if now.timeIntervalSince(start) < min(nowWindow, max(60, end.timeIntervalSince(start))) { return .now }
        return .left(minutes: max(1, Int((end.timeIntervalSince(now) / 60).rounded(.up))))
    }
}
