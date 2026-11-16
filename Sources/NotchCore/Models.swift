import Foundation

public enum Module: String, Codable, CaseIterable, Identifiable {
    case dashboard, media, calendar, todo, notes, pomodoro, dayProgress, screenTime, health, weather, shelf, snap, bluetooth, system, translation, code, agents, notifications
    public var id: String { rawValue }
    public var title: String { loc(englishTitle) }
    var englishTitle: String {
        switch self {
        case .dayProgress: return "Day Progress"
        case .screenTime: return "Screen Time"
        case .todo: return "Todo"
        case .snap: return "Window Snap"
        case .system: return "System Monitor"
        case .code: return "Code Hosting"
        case .agents: return "Agentic Coding"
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
        case .agents: return "laptopcomputer"
        case .notifications: return "bell.badge"
        }
    }
}

public struct Note: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var title: String
    public var body: String
    public var updated = Date()
    public var deletedAt: Date?
    /// The Apple Notes note this one was last sent to, so sending again updates it instead of duplicating.
    public var appleNoteID: String?
    public init(title: String = "Untitled", body: String = "") { self.title = title; self.body = body }
}

public struct Todo: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var title: String
    public var completed = false
    public var completedAt: Date?
    public var deletedAt: Date?
    public var reminderID: String?
    /// Optional due date (added after 0.3.0; older saves decode it as nil).
    public var due: Date?
    public init(title: String, due: Date? = nil) { self.title = title; self.due = due }
}

/// The date chips above the task list: Day, Overdue, Upcoming, No date, All.
public enum TaskDateFilter: String, CaseIterable, Identifiable {
    case day, overdue, upcoming, noDate, all
    public var id: String { rawValue }
    public var title: String { loc(englishTitle) }
    var englishTitle: String {
        switch self {
        case .day: return "Day"
        case .overdue: return "Overdue"
        case .upcoming: return "Upcoming"
        case .noDate: return "No date"
        case .all: return "All"
        }
    }
    /// Day = due today; Overdue = unfinished and past due; Upcoming = due after today.
    public func matches(due: Date?, done: Bool, now: Date, calendar: Calendar = .current) -> Bool {
        switch self {
        case .all: return true
        case .noDate: return due == nil
        case .day: return due.map { calendar.isDate($0, inSameDayAs: now) } ?? false
        case .overdue: return !done && (due.map { $0 < now } ?? false)
        case .upcoming:
            guard let due, let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return false }
            return due >= tomorrow
        }
    }
}

public struct ShelfItem: Codable, Identifiable {
    public var id = UUID()
    public var bookmark: Data
    public var name: String
    public init(bookmark: Data, name: String) { self.bookmark = bookmark; self.name = name }
}

public enum FocusPhase: String, Codable, CaseIterable { case work, shortBreak, longBreak }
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

extension Preferences {
    /// Saved row order, repaired so every phase appears exactly once.
    public var focusPhases: [FocusPhase] {
        var seen = Set<FocusPhase>()
        let saved = (focusOrder ?? []).filter { seen.insert($0).inserted }
        return saved + FocusPhase.allCases.filter { !seen.contains($0) }
    }
    public mutating func moveFocusPhase(_ phase: FocusPhase, by offset: Int) {
        var order = focusPhases
        guard let from = order.firstIndex(of: phase) else { return }
        let to = min(order.count - 1, max(0, from + offset))
        guard to != from else { return }
        order.remove(at: from); order.insert(phase, at: to)
        focusOrder = order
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
    /// Which display hosts the notch (its NSScreenNumber); nil picks the built-in one automatically.
    public var displayNumber: Int?
    /// For displays without a camera notch: nudge sideways, and the pill's width when collapsed.
    public var notchOffsetX: Double?
    public var pillWidth: Double?
    /// EXPERIMENTAL, untested on touch hardware: bigger hit targets, an always-visible handle, a close button and no
    /// hover-only closing, for touchscreen Macs. nil/false keeps the original behavior.
    public var touchMode: Bool?
    /// Optional update check (off unless true): once a day, asks GitHub for the newest release.
    public var checkForUpdates: Bool?
    public var lastUpdateCheck: Date?
    /// Interface language code ("es", "pt-BR"...); nil follows the Mac's language. Applies after a restart.
    public var language: String?
    /// Sky drawn behind the Weather module (default on) and a weather chip in the dashboard header (default on).
    public var weatherSky: Bool?
    public var headerWeather: Bool?
    /// Surface look (Settings > Layout > Appearance); nil means the standard solid surface.
    public var surfaceGlass: Bool?
    public var glassDepth: Double?
    public var surfaceTint: Double?
    public var surfaceReach: Double?
    public var surfaceClear: Double?
    public var reducedMotion = false
    /// Volume and brightness keys show in the notch instead of the macOS HUD (needs Accessibility).
    public var replaceSystemHUD: Bool?
    /// Notification banners shown in the notch (off unless true; needs Accessibility), apps switched off, apps seen, and whether text is shown.
    public var notificationsEnabled: Bool?
    public var notificationHiddenApps: [String]?
    public var notificationSeenApps: [String]?
    public var notificationShowText: Bool?
    public var width = 1000.0
    /// Layout migrations applied to this file; 1 = per-module widths (old 940 pt default becomes 1000 pt).
    public var layoutRevision: Int?
    public var hoverDelay: HoverDelay?
    /// Exact hover delay from the slider, in seconds; nil uses the `hoverDelay` preset.
    public var hoverDelaySeconds: Double?
    public var deactivation: Deactivation?
    public var openAnimation: OpenAnimation?
    public var hideSpeed: HideSpeed?
    /// Covers the menu bar with black while the notch is open, so the panel reads as one surface.
    public var hideMenuBar: Bool?
    /// Media visualizer: "bars" (default), "wave" or "off".
    public var mediaVisualizer: String?
    public var todoCompact: Bool?
    /// true once tasks have been dragged into a custom order; nil/false sorts them by due date.
    public var todoManualOrder: Bool?
    /// Accent palette raw value ("mint", "sky", "rose", "amber", "lavender"); nil means mint.
    public var accent: String?
    /// "RRGGBB" for the color chosen with the custom picker (used when `accent` is "custom").
    public var accentCustom: String?
    /// New Agentic Coding sessions open in the desktop app (nil/true) or in Terminal running the CLI (false).
    public var agentOpenInApp: Bool?
    /// Peek cards that swell out of the collapsed notch when something happens (default on).
    public var peeksEnabled: Bool?
    /// Window snap zones shown while dragging a window to the top of the screen.
    public var snapZonesEnabled: Bool?
    public var snapZoneLayouts: [String]?
    /// Layouts the user drew (Settings > Snap Zones); they join the drag-to-snap list by their `zoneID`.
    public var customSnapZones: [CustomSnapZone]?
    public var snapHintHeight: Double?
    /// Enabled drop tiles in order (nil = defaults) and how many rows they use.
    public var dropTiles: [DropTile]?
    public var dropTileRows: Int?
    public var activityOrder: [CollapsedActivity]?
    public var activityDisabled: [CollapsedActivity]?
    public var activityInterval: Double?
    public var activityTransition: ActivityTransition?
    /// Display order of the Pomodoro phase rows (drag to reorder in Edit mode).
    public var focusOrder: [FocusPhase]?
    public var usageEnabled = false
    public var mediaEnabled = true
    public var mediaApp = "Auto"
    /// Apps whose playback stays out of the notch (bundle IDs), and apps seen playing (for the Settings list).
    public var mediaHiddenApps: [String]?
    public var mediaSeenApps: [String]?
    /// A track paused for a minute leaves the notch until it plays again.
    public var mediaHideWhenPaused: Bool?
    /// Synced lyrics in the Media module (off unless true): looks the song up on lrclib.net.
    public var showLyrics: Bool?
    /// Global shortcuts by action (a saved key with nil keyCode means cleared; missing means the default).
    public var shortcuts: [String: Shortcut]?
    public var city = ""
    public var weatherPlace: WeatherPlace?
    /// Weather follows the Mac's location (refreshed with the forecast) instead of a chosen city.
    public var weatherFollowsLocation: Bool?
    public var launcherBundleIDs: [String]?
    /// Launcher buttons that can open an app, a web address or run a Shortcuts shortcut (see DashboardKit).
    public var launcherActions: [LauncherItem]?
    /// Buttons in the dashboard's quick-toggle widget (up to four).
    public var quickToggles: [QuickToggle]?
    public var dashboardSlots: [DashboardWidget]?
    public var dashboardTwoRows: Bool?
    /// Unused since 0.7.1 (the switcher shows every enabled module); kept so older saves still decode.
    public var dockModules: [Module]?
    /// Asks macOS to leave OpenNotch out of screenshots, recordings and screen sharing (best effort).
    public var hideFromCapture: Bool?
    public var waterGoal: Int?
    /// Eye-break reminder every N minutes of use (nil or 0 = off), and how long the overlay stays (seconds).
    public var eyeBreakMinutes: Int?
    public var eyeBreakSeconds: Int?
    public var breakGoal: Int?
    public var mindfulGoalMinutes: Int?
    public var revealTimerCompletion: Bool?
    public var timerSound: String?
    /// Fahrenheit and mph; new installs follow the region (United States) until the user chooses.
    public var fahrenheit = Locale.current.measurementSystem == .us
    public var repository = ""
    /// Code Hosting sources across GitHub, GitLab, Bitbucket and Jira; nil means the single `repository` above.
    public var codeSources: [CodeSource]?
    public var codeFilter: CodeFilter?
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
    /// Finished days for the weekly report and export (see HealthHistory).
    public var healthHistory: [HealthDay]?
    public var usageDay = Day.key(Date())
    public var usage: [UsageEntry] = []
    public var preferences = Preferences()
    public init() {}
}

/// Widgets that can be placed in the dashboard's eight slots (four columns, one or two rows).
public enum DashboardWidget: String, Codable, CaseIterable, Identifiable {
    case summary, upNext, todo, launcher, notes, pomodoro, reminders, dayProgress, quickToggles, nowPlaying, weather, system, agents, quote
    public var id: String { rawValue }
    public var title: String { loc(englishTitle) }
    var englishTitle: String {
        switch self {
        case .summary: return "Today"
        case .upNext: return "Up next"
        case .todo: return "Todo"
        case .launcher: return "Launcher"
        case .notes: return "Notes"
        case .pomodoro: return "Pomodoro"
        case .reminders: return "Reminders"
        case .dayProgress: return "Day Progress"
        case .quickToggles: return "Quick toggles"
        case .nowPlaying: return "Now Playing"
        case .weather: return "Weather"
        case .system: return "System"
        case .agents: return "Agentic Coding"
        case .quote: return "Quote of the day"
        }
    }
    public var symbol: String {
        switch self {
        case .summary: return "clock"
        case .upNext: return "calendar"
        case .todo, .reminders: return "checklist"
        case .launcher: return "square.grid.2x2"
        case .notes: return "note.text"
        case .pomodoro: return "timer"
        case .dayProgress: return "sun.horizon"
        case .quickToggles: return "switch.2"
        case .nowPlaying: return "music.note"
        case .weather: return "cloud.sun"
        case .system: return "chart.bar.xaxis"
        case .agents: return "laptopcomputer"
        case .quote: return "quote.opening"
        }
    }
    /// Row-major: slots 0–3 are the top row, 4–7 the bottom row.
    public static let defaultSlots: [DashboardWidget] = [.summary, .nowPlaying, .reminders, .upNext, .todo, .notes, .pomodoro, .quickToggles]
}

extension Preferences {
    public var dashboardWidgets: [DashboardWidget] {
        let chosen = dashboardSlots ?? DashboardWidget.defaultSlots
        return (0..<8).map { chosen.indices.contains($0) ? chosen[$0] : DashboardWidget.defaultSlots[$0] }
    }
    public var dashboardRows: Int { (dashboardTwoRows ?? false) ? 2 : 1 }
    public mutating func setDashboardWidget(_ widget: DashboardWidget, at slot: Int) {
        guard (0..<8).contains(slot) else { return }
        var slots = dashboardWidgets; slots[slot] = widget; dashboardSlots = slots
    }
}

extension Preferences {
    /// The switcher under the open notch: every enabled module, in the user's order.
    public var dock: [Module] { modules }
}
