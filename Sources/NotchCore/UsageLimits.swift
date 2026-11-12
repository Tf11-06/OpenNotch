import Foundation

/// One rate-limit window (the 5-hour or the weekly one) of a coding agent's plan.
public struct UsageWindow: Equatable {
    public var usedPercent: Double
    public var windowMinutes: Int
    public var resetsAt: Date?
    public init(usedPercent: Double, windowMinutes: Int, resetsAt: Date? = nil) {
        self.usedPercent = usedPercent; self.windowMinutes = windowMinutes; self.resetsAt = resetsAt
    }
    /// Percent used, clamped to 0...100.
    public var clamped: Double { min(100, max(0, usedPercent)) }
    /// A window that already reset reads as unused until the agent reports again.
    public func isStale(at now: Date) -> Bool { resetsAt.map { $0 <= now } ?? false }
}

/// 5-hour and weekly usage for one agent, read from data the agent itself writes locally.
public struct AgentUsage: Equatable {
    public var agent: AgentKind
    public var fiveHour: UsageWindow?
    public var weekly: UsageWindow?
    /// When the agent recorded these numbers.
    public var recordedAt: Date
    public init(agent: AgentKind, fiveHour: UsageWindow?, weekly: UsageWindow?, recordedAt: Date) {
        self.agent = agent; self.fiveHour = fiveHour; self.weekly = weekly; self.recordedAt = recordedAt
    }
}

public enum UsageLimits {
    /// Agents that record their plan limits somewhere local and documented-by-use. Codex writes them into its
    /// session rollouts (`token_count` events carry `rate_limits`). Claude Code exposes its limits only to a
    /// status line command, and Cursor not at all, so those show an explanation instead of a number.
    public static func hasLocalSource(_ agent: AgentKind) -> Bool { agent == .codex }

    /// Reads the newest `token_count` event's `rate_limits` from Codex rollout text (JSON lines).
    /// `fallback` stamps events that carry no timestamp (the file's modification date).
    public static func parseCodex(rollout: String, fallback: Date = Date()) -> AgentUsage? {
        for line in rollout.split(separator: "\n", omittingEmptySubsequences: true).reversed() {
            guard line.contains("rate_limits"),
                  let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let payload = object["payload"] as? [String: Any], payload["type"] as? String == "token_count",
                  let limits = payload["rate_limits"] as? [String: Any] else { continue }
            let recorded = (object["timestamp"] as? String).flatMap(parseDate) ?? fallback
            let windows = ["primary", "secondary"].compactMap { (limits[$0] as? [String: Any]).flatMap { window($0, recorded: recorded) } }
            guard !windows.isEmpty else { continue }
            // Classify by length, not by name: 300 minutes is the 5-hour window, a week is 10080.
            let five = windows.first { $0.windowMinutes > 0 && $0.windowMinutes <= 600 }
            let week = windows.first { $0.windowMinutes > 600 }
            return AgentUsage(agent: .codex, fiveHour: five, weekly: week, recordedAt: recorded)
        }
        return nil
    }

    static func window(_ raw: [String: Any], recorded: Date) -> UsageWindow? {
        guard let used = (raw["used_percent"] as? NSNumber)?.doubleValue else { return nil }
        let minutes = (raw["window_minutes"] as? NSNumber)?.intValue ?? 0
        var reset: Date?
        if let at = (raw["resets_at"] as? NSNumber)?.doubleValue { reset = Date(timeIntervalSince1970: at) }
        else if let seconds = (raw["resets_in_seconds"] as? NSNumber)?.doubleValue { reset = recorded.addingTimeInterval(seconds) }
        return UsageWindow(usedPercent: used, windowMinutes: minutes, resetsAt: reset)
    }

    static func parseDate(_ text: String) -> Date? {
        let fractional = ISO8601DateFormatter(); fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    /// "2h 5m", "3d 4h", "now".
    public static func resetText(_ date: Date?, now: Date) -> String? {
        guard let date else { return nil }
        let seconds = Int(date.timeIntervalSince(now))
        if seconds <= 0 { return "now" }
        let minutes = (seconds + 59) / 60
        if minutes < 60 { return "\(minutes)m" }
        if minutes < 24 * 60 { return minutes % 60 == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h \(minutes % 60)m" }
        let days = minutes / (24 * 60), hours = (minutes % (24 * 60)) / 60
        return hours == 0 ? "\(days)d" : "\(days)d \(hours)h"
    }
}
