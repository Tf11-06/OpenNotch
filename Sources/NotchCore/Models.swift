import Foundation

public enum Module: String, Codable, CaseIterable, Identifiable {
    case dashboard, media, calendar, todo, notes, pomodoro, dayProgress, screenTime, health, weather, shelf, snap, bluetooth, system, translation, code
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .dayProgress: return "Day Progress"
        case .screenTime: return "Screen Time"
        case .todo: return "Todo"
        case .snap: return "Window Snap"
        case .system: return "System Monitor"
        case .code: return "Code Hosting"
        default: return rawValue.capitalized
        }
    }
    public var symbol: String {
        switch self {
        case .dashboard: return "square.grid.2x2"
        case .media: return "music.note"
        case .calendar: return "calendar"
        case .todo: return "checklist"
        case .notes: return "note.text"
        case .pomodoro: return "timer"
        case .dayProgress: return "sun.horizon"
        case .screenTime: return "hourglass"
        case .health: return "figure.mind.and.body"
        case .weather: return "cloud.sun"
        case .shelf: return "tray"
        case .snap: return "rectangle.split.2x1"
        case .bluetooth: return "headphones"
        case .system: return "chart.bar.xaxis"
        case .translation: return "character.bubble"
        case .code: return "chevron.left.forwardslash.chevron.right"
        }
    }
}

public struct Note: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var title: String
    public var body: String
    public var updated = Date()
    public var deletedAt: Date?
    public init(title: String = "Untitled", body: String = "") { self.title = title; self.body = body }
}

public struct Todo: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var title: String
    public var completed = false
    public var completedAt: Date?
    public var deletedAt: Date?
    public var reminderID: String?
    public init(title: String) { self.title = title }
}

public struct ShelfItem: Codable, Identifiable {
    public var id = UUID()
    public var bookmark: Data
    public var name: String
    public init(bookmark: Data, name: String) { self.bookmark = bookmark; self.name = name }
}

public enum FocusPhase: String, Codable { case work, shortBreak, longBreak }
public struct FocusTimer: Codable, Equatable {
    public var phase: FocusPhase = .work
    public var workMinutes = 25
    public var breakMinutes = 5
    public var longBreakMinutes = 15
    public var completedSessions = 0
    public var deadline: Date?
    public var pausedRemaining: TimeInterval?
    public var sessionDuration: TimeInterval?
    public init() {}
    public var duration: TimeInterval {
        sessionDuration ?? Double(max(1, phase == .work ? workMinutes : (phase == .shortBreak ? breakMinutes : longBreakMinutes))) * 60
    }
    public func remaining(at now: Date) -> TimeInterval {
        if let deadline { return max(0, deadline.timeIntervalSince(now)) }
        return pausedRemaining ?? duration
    }
    public mutating func toggle(at now: Date) {
        if deadline != nil { pausedRemaining = remaining(at: now); deadline = nil }
        else {
            let seconds = remaining(at: now)
            sessionDuration = duration
            deadline = now.addingTimeInterval(seconds); pausedRemaining = nil
        }
    }
    public mutating func reset() { deadline = nil; pausedRemaining = nil; sessionDuration = nil }
    @discardableResult public mutating func finishIfDue(at now: Date) -> Bool {
        guard let deadline, deadline <= now else { return false }
        advance(); return true
    }
    public mutating func advance(completed: Bool = true) {
        if phase == .work {
            if completed { completedSessions += 1 }
            phase = completedSessions > 0 && completedSessions % 4 == 0 ? .longBreak : .shortBreak
        }
        else { phase = .work }
        reset()
    }
}

public struct HealthDay: Codable {
    public var day: String
    public var water = 0
    public var breaks = 0
    public var mindfulSeconds = 0
    public var lastBreak = Date()
    public init(day: String = Day.key(Date())) { self.day = day }
}
public enum Day {
    public static func key(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    public static func progress(_ date: Date, calendar: Calendar = .current) -> Double {
        guard let interval = calendar.dateInterval(of: .day, for: date) else { return 0 }
        return min(1, max(0, date.timeIntervalSince(interval.start) / interval.duration))
    }
}

public struct UsageEntry: Codable, Identifiable {
    public var id: String { bundleID }
    public var bundleID: String
    public var name: String
    public var seconds: Double
    public var switches: Int
    public init(bundleID: String, name: String, seconds: Double = 0, switches: Int = 0) {
        self.bundleID = bundleID; self.name = name; self.seconds = seconds; self.switches = switches
    }
}
public struct Profile: Codable, Identifiable {
    public var id = UUID()
    public var name: String
    public var modules: [Module]
    public var startHour: Int?
    public var displayName: String {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? "Untitled profile" : value
    }
    public init(name: String, modules: [Module], startHour: Int? = nil) {
        self.name = name; self.modules = modules; self.startHour = startHour
    }
}
public struct Preferences: Codable {
    public var modules = Module.allCases
    public var defaultModule: Module = .dashboard
    public var expandOnHover = true
    public var allDisplays = false
    public var reducedMotion = false
    public var width = 940.0
    public var usageEnabled = false
    public var mediaEnabled = false
    public var mediaApp = "Music"
    public var city = ""
    public var weatherPlace: WeatherPlace?
    public var launcherBundleIDs: [String]?
    public var waterGoal: Int?
    public var breakGoal: Int?
    public var mindfulGoalMinutes: Int?
    public var revealTimerCompletion: Bool?
    public var timerSound: String?
    public var fahrenheit = false
    public var ollamaModel = "llama3.2"
    public var repository = ""
    public var scheduledProfiles = false
    public var profiles = [Profile(name: "Work", modules: [.dashboard, .calendar, .todo, .notes, .pomodoro, .code, .shelf, .system], startHour: 9),
                           Profile(name: "Personal", modules: [.dashboard, .media, .health, .weather, .shelf], startHour: 18)]
    public init() {}
}
public struct WeatherPlace: Codable, Equatable, Identifiable {
    public var id: String { "\(latitude),\(longitude)" }
    public var name: String
    public var latitude: Double
    public var longitude: Double
    public init(name: String, latitude: Double, longitude: Double) {
        self.name = name; self.latitude = latitude; self.longitude = longitude
    }
}
public struct SavedState: Codable {
    public var version = 1
    public var notes: [Note] = []
    public var todos: [Todo] = []
    public var shelf: [ShelfItem] = []
    public var focus = FocusTimer()
    public var health = HealthDay()
    public var usageDay = Day.key(Date())
    public var usage: [UsageEntry] = []
    public var preferences = Preferences()
    public init() {}
}
