import Foundation

/// Health history: finished days kept for a weekly report and export, and the eye-break clock.
public enum HealthHistory {
    /// About four months of days; older ones are dropped.
    public static let keepDays = 120

    /// Adds a finished day to the archive (replacing the same day) unless nothing was logged, newest last.
    public static func archive(_ day: HealthDay, into history: inout [HealthDay]) {
        guard day.water > 0 || day.breaks > 0 || day.mindfulSeconds > 0 else { return }
        history.removeAll { $0.day == day.day }
        history.append(day)
        history.sort { $0.day < $1.day }
        if history.count > keepDays { history.removeFirst(history.count - keepDays) }
    }

    /// The last `days` days ending today, oldest first; days with nothing logged are empty entries.
    public static func recent(days: Int, today: HealthDay, history: [HealthDay], now: Date = Date(), calendar: Calendar = .current) -> [HealthDay] {
        (0..<days).reversed().map { back in
            let date = calendar.date(byAdding: .day, value: -back, to: now) ?? now
            let key = Day.key(date, calendar: calendar)
            if key == today.day { return today }
            return history.first { $0.day == key } ?? HealthDay(day: key)
        }
    }

    public struct Report: Equatable {
        public var water = 0, breaks = 0, mindfulMinutes = 0
        /// Days (of the window) that reached each goal.
        public var waterDays = 0, breakDays = 0, mindfulDays = 0
        /// Consecutive days up to today (or yesterday, if today isn't done yet) that met the water goal.
        public var waterStreak = 0
        public var bestWaterDay: String?
    }

    public static func report(_ days: [HealthDay], waterGoal: Int, breakGoal: Int, mindfulGoalMinutes: Int) -> Report {
        var report = Report()
        for day in days {
            report.water += day.water; report.breaks += day.breaks; report.mindfulMinutes += day.mindfulSeconds / 60
            if waterGoal > 0, day.water >= waterGoal { report.waterDays += 1 }
            if breakGoal > 0, day.breaks >= breakGoal { report.breakDays += 1 }
            if mindfulGoalMinutes > 0, day.mindfulSeconds >= mindfulGoalMinutes * 60 { report.mindfulDays += 1 }
        }
        if let best = days.max(by: { $0.water < $1.water }), best.water > 0 { report.bestWaterDay = best.day }
        var streak = 0
        for (offset, day) in days.reversed().enumerated() {
            if waterGoal > 0, day.water >= waterGoal { streak += 1 }
            else if offset == 0 { continue }   // today may still be in progress
            else { break }
        }
        report.waterStreak = streak
        return report
    }

    public static func csv(_ days: [HealthDay]) -> String {
        var lines = ["date,water_glasses,breaks,mindful_minutes"]
        for day in days { lines.append("\(day.day),\(day.water),\(day.breaks),\(day.mindfulSeconds / 60)") }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func json(_ days: [HealthDay]) throws -> Data {
        struct Row: Encodable { var date: String; var water: Int; var breaks: Int; var mindfulMinutes: Int }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(days.map { Row(date: $0.day, water: $0.water, breaks: $0.breaks, mindfulMinutes: $0.mindfulSeconds / 60) })
    }
}

/// Counts time spent actively at the Mac and says when an eye break is due (every `interval` of use).
/// A stretch of idleness of at least `idleReset` counts as a break already and starts the count over.
public struct EyeBreakClock: Equatable {
    public var interval: TimeInterval
    public var idleReset: TimeInterval = 60
    public private(set) var active: TimeInterval = 0
    public init(interval: TimeInterval) { self.interval = interval }

    /// Feed each sample: how long it covers and how long the Mac had been idle. True when a break is due.
    public mutating func advance(elapsed: TimeInterval, idle: TimeInterval) -> Bool {
        if idle >= idleReset { active = 0; return false }
        active += elapsed
        guard interval > 0, active >= interval else { return false }
        active = 0
        return true
    }
    public mutating func reset() { active = 0 }
}
