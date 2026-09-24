import Foundation

/// Deterministic pointer intent, independent of AppKit so edge cases can be tested.
public struct HoverIntent {
    private var enteredAt: TimeInterval?
    private var exitedAt: TimeInterval?
    private var suppressed = false
    public init() {}
    public mutating func suppressUntilExit() {
        suppressed = true; enteredAt = nil; exitedAt = nil
    }
    public mutating func update(time: TimeInterval, inTrigger: Bool, inExpandedRegion: Bool,
                                expanded: Bool, automaticOpening: Bool, holdOpen: Bool,
                                openDelay: TimeInterval = 0.14, closeDelay: TimeInterval = 0.32) -> Bool? {
        if suppressed {
            if !inTrigger { suppressed = false }
            enteredAt = nil; exitedAt = nil
            return nil
        }
        if expanded {
            enteredAt = nil
            if inExpandedRegion || holdOpen { exitedAt = nil; return nil }
            if exitedAt == nil { exitedAt = time }
            if time - (exitedAt ?? time) >= closeDelay { exitedAt = nil; return false }
        } else {
            exitedAt = nil
            guard automaticOpening && inTrigger else { enteredAt = nil; return nil }
            if enteredAt == nil { enteredAt = time }
            if time - (enteredAt ?? time) >= openDelay { enteredAt = nil; return true }
        }
        return nil
    }
}

public enum NotchLayout {
    public static let openResponse = 0.38
    public static let damping = 0.88
    public static let closeDuration = 0.24
    public static let settleDuration = 0.48
    public static let dockHeight = 34.0
    public static let dockGap = 10.0
    public static func contentHeight(module: Module, roomy: Bool, shelfEmpty: Bool) -> Double {
        if roomy { return 392 }
        switch module {
        case .dashboard: return 250
        case .shelf: return shelfEmpty ? 148 : 224
        case .notes: return 222
        case .media: return 246
        case .calendar, .todo, .translation, .code: return 256
        default: return 238
        }
    }
    public static func width(module: Module, preferred: Double) -> Double {
        let preferred = min(1080, max(760, preferred))
        return module == .dashboard ? preferred : max(760, preferred * 0.84)
    }
}
public struct MediaProgress {
    public var duration: Double
    public var position: Double
    public var playing: Bool
    public var sampledAt: Date
    public init(duration: Double, position: Double, playing: Bool, sampledAt: Date) {
        self.duration = duration; self.position = position; self.playing = playing; self.sampledAt = sampledAt
    }
    public func elapsed(at date: Date) -> Double {
        guard duration.isFinite, position.isFinite, duration > 0 else { return 0 }
        return min(duration, max(0, position + (playing ? max(0, date.timeIntervalSince(sampledAt)) : 0)))
    }
}
