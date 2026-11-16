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
    /// Agents whose plan limits OpenNotch can read locally. Codex writes them into its session rollouts
    /// (`token_count` events carry `rate_limits`). Claude Code hands them only to its status line command, so
    /// OpenNotch reads them once that is switched on (`StatusLineConfig`). Cursor exposes none.
    public static func hasLocalSource(_ agent: AgentKind) -> Bool { agent == .codex || agent == .claude }

    /// Claude Code's documented status line input: `rate_limits.five_hour` and `.seven_day`, each with
    /// `used_percentage` (0-100) and `resets_at` (Unix seconds). Present only for Pro and Max plans, and only
    /// after the first reply of a session, so a missing block is "no data yet", not an error.
    public static func parseClaude(statusLine json: Data, recordedAt: Date = Date()) -> AgentUsage? {
        guard let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let limits = object["rate_limits"] as? [String: Any] else { return nil }
        func window(_ key: String, minutes: Int) -> UsageWindow? {
            guard let raw = limits[key] as? [String: Any], let used = (raw["used_percentage"] as? NSNumber)?.doubleValue else { return nil }
            return UsageWindow(usedPercent: used, windowMinutes: minutes, resetsAt: (raw["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) })
        }
        let five = window("five_hour", minutes: 300), week = window("seven_day", minutes: 10080)
        guard five != nil || week != nil else { return nil }
        return AgentUsage(agent: .claude, fiveHour: five, weekly: week, recordedAt: recordedAt)
    }

    /// Codex's own answer to `account/rateLimits/read` (app-server protocol): one JSON-RPC response line. Uses the
    /// "codex" bucket of `rateLimitsByLimitId` when there is one, else the single-bucket `rateLimits`. Windows are
    /// told apart by `windowDurationMins` (300 is the 5-hour window, 10080 the weekly one), never by name.
    /// Only the two windows are kept: the response also carries account details that must not be stored.
    public static func parseCodex(rateLimitsResponse json: Data, recordedAt: Date = Date()) -> AgentUsage? {
        guard let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any], object["error"] == nil,
              let result = object["result"] as? [String: Any] else { return nil }
        let byID = result["rateLimitsByLimitId"] as? [String: Any]
        guard let snapshot = (byID?["codex"] as? [String: Any]) ?? (result["rateLimits"] as? [String: Any]) else { return nil }
        let windows: [UsageWindow] = ["primary", "secondary"].compactMap { key in
            guard let raw = snapshot[key] as? [String: Any], let used = (raw["usedPercent"] as? NSNumber)?.doubleValue else { return nil }
            return UsageWindow(usedPercent: used, windowMinutes: (raw["windowDurationMins"] as? NSNumber)?.intValue ?? 0,
                               resetsAt: (raw["resetsAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) })
        }
        guard !windows.isEmpty else { return nil }
        let five = windows.first { $0.windowMinutes > 0 && $0.windowMinutes <= 600 }
        let week = windows.first { $0.windowMinutes > 600 }
        guard five != nil || week != nil else { return nil }
        return AgentUsage(agent: .codex, fiveHour: five, weekly: week, recordedAt: recordedAt)
    }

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

/// The Claude Code status line entry that feeds limits to OpenNotch. Claude Code allows one status line
/// command, so an existing one is kept and run by OpenNotch's command (its output is passed through).
public enum StatusLineConfig {
    public static let marker = "--statusline"
    public static func command(executable: String) -> String { "'\(executable.replacingOccurrences(of: "'", with: "'\\''"))' \(marker)" }
    public static func isOurs(_ entry: Any?) -> Bool {
        guard let command = (entry as? [String: Any])?["command"] as? String else { return false }
        return command.hasSuffix(" \(marker)") && command.contains("OpenNotch")
    }
    /// The status line the user had before (nil: none), so it can be chained and later restored.
    public static func previous(in settings: [String: Any]) -> [String: Any]? {
        guard let entry = settings["statusLine"] as? [String: Any], !isOurs(entry) else { return nil }
        return entry
    }
    public static func install(into settings: [String: Any], executable: String) -> [String: Any] {
        var result = settings
        var entry: [String: Any] = ["type": "command", "command": command(executable: executable)]
        if let existing = settings["statusLine"] as? [String: Any], let padding = existing["padding"] { entry["padding"] = padding }
        result["statusLine"] = entry
        return result
    }
    /// Puts `previous` back (or removes the entry when there was none), only if the current one is ours.
    public static func remove(from settings: [String: Any], restoring previous: [String: Any]?) -> [String: Any] {
        guard isOurs(settings["statusLine"]) else { return settings }
        var result = settings
        if let previous { result["statusLine"] = previous } else { result.removeValue(forKey: "statusLine") }
        return result
    }
}
