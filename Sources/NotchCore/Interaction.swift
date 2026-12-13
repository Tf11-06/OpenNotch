import Foundation

/// Deterministic pointer intent, independent of AppKit so edge cases can be tested.
public struct HoverIntent {
    private var enteredAt: TimeInterval?
    private var exitedAt: TimeInterval?
    private var suppressed = false
    /// Set when opened by keyboard, URL or an event: hover-leave only applies once the pointer has visited the panel.
    private var awaitingPointer = false
    public init() {}
    /// An open or close delay is counting down: it needs samples even while the pointer stays still.
    public var timing: Bool { enteredAt != nil || exitedAt != nil }
    public mutating func openedWithoutPointer() { awaitingPointer = true; exitedAt = nil }
    public mutating func suppressUntilExit() {
        suppressed = true; enteredAt = nil; exitedAt = nil
    }
    public mutating func update(time: TimeInterval, inTrigger: Bool, inExpandedRegion: Bool,
                                expanded: Bool, automaticOpening: Bool, holdOpen: Bool,
                                openDelay: TimeInterval = 0.14, closeDelay: TimeInterval = 0.32,
                                closeOnLeave: Bool = true) -> Bool? {
        if suppressed {
            if !inTrigger { suppressed = false }
            enteredAt = nil; exitedAt = nil
            return nil
        }
        if expanded {
            enteredAt = nil
            if awaitingPointer {
                if inExpandedRegion { awaitingPointer = false }
                exitedAt = nil; return nil
            }
            // "Click outside" deactivation: leaving never closes; the app's outside-click monitor does.
            if inExpandedRegion || holdOpen || !closeOnLeave { exitedAt = nil; return nil }
            if exitedAt == nil { exitedAt = time }
            if time - (exitedAt ?? time) >= closeDelay { exitedAt = nil; return false }
        } else {
            exitedAt = nil; awaitingPointer = false
            guard automaticOpening && inTrigger else { enteredAt = nil; return nil }
            if enteredAt == nil { enteredAt = time }
            if time - (enteredAt ?? time) >= openDelay { enteredAt = nil; return true }
        }
        return nil
    }
}

/// Behavior options from Settings ▸ Notch (all optional in saved state; nil means the default).
public enum HoverDelay: String, Codable, CaseIterable, Identifiable {
    case instant, short, standard, long
    public var id: String { rawValue }
    public var title: String { loc(["Instant", "Short", "Default", "Long"][Self.allCases.firstIndex(of: self)!]) }
    public var seconds: TimeInterval { [0, 0.07, 0.14, 0.35][Self.allCases.firstIndex(of: self)!] }
    /// Delays the Settings slider offers.
    public static let range: ClosedRange<TimeInterval> = 0...1
    /// The delay to use: the slider's value kept within `range`, else the preset, else the default.
    public static func resolved(custom: Double?, preset: HoverDelay?) -> TimeInterval {
        guard let custom, custom.isFinite else { return (preset ?? .standard).seconds }
        return min(range.upperBound, max(range.lowerBound, custom))
    }
}
public enum Deactivation: String, Codable, CaseIterable, Identifiable {
    case mouseLeave, clickOutside
    public var id: String { rawValue }
    public var title: String { loc(self == .mouseLeave ? "Mouse leave" : "Click outside") }
}
public enum OpenAnimation: String, Codable, CaseIterable, Identifiable {
    case standard, smooth, bouncy, snappy
    public var id: String { rawValue }
    public var title: String { loc(["Default", "Smooth", "Bouncy", "Snappy"][Self.allCases.firstIndex(of: self)!]) }
    /// Spring response and damping for the open animation.
    public var spring: (response: Double, damping: Double) {
        switch self {
        case .standard: return (0.38, 0.88)
        case .smooth: return (0.5, 1.0)
        case .bouncy: return (0.42, 0.68)
        case .snappy: return (0.26, 0.9)
        }
    }
    /// How long the window keeps its larger frame while the spring settles.
    public var settle: Double { spring.response * (spring.damping < 0.8 ? 1.7 : 1.25) }
}
public enum HideSpeed: String, Codable, CaseIterable, Identifiable {
    case fast, standard, relaxed
    public var id: String { rawValue }
    public var title: String { loc(["Fast", "Default", "Relaxed"][Self.allCases.firstIndex(of: self)!]) }
    /// Grace period after the pointer leaves, then the collapse animation length.
    public var closeDelay: TimeInterval { [0.12, 0.32, 0.7][Self.allCases.firstIndex(of: self)!] }
    public var closeDuration: Double { [0.16, 0.24, 0.34][Self.allCases.firstIndex(of: self)!] }
}

public enum NotchLayout {
    /// Horizontal inset for content inside the open surface: the 16 pt top shoulder plus 14 pt of air,
    /// so nothing sits against the visible border.
    public static let sideInset = 30.0
    public static let dockHeight = 34.0
    public static let dockGap = 10.0
    /// Breathing room between the camera housing and the first row of content.
    public static let belowNotch = 8.0
    /// Content height below the notch band. Most modules use a compact 150 pt total.
    public static func contentHeight(module: Module, roomy: Bool, shelfEmpty: Bool, dashboardRows: Int = 1, mediaCompact: Bool = false) -> Double {
        // Media is tall by default; its own control shrinks it to the standard band instead of using "roomy".
        if module == .media { return mediaCompact ? 118 : 228 }
        if roomy { return 250 }
        switch module {
        case .dashboard: return dashboardRows == 1 ? 118 : 236
        case .notes: return 212
        case .screenTime: return 200
        case .shelf: return shelfEmpty ? 118 : 150
        default: return 118
        }
    }
    /// Per-module panel width; the dashboard follows the user's preferred width.
    public static let minDashboardWidth = 760.0, maxDashboardWidth = 1120.0, defaultDashboardWidth = 1000.0
    public static func width(module: Module, preferred: Double) -> Double {
        switch module {
        case .dashboard: return min(maxDashboardWidth, max(minDashboardWidth, preferred))
        case .system: return 960
        case .calendar: return 880
        case .media, .weather, .screenTime: return 810
        case .shelf, .translation, .notes, .snap: return 790
        case .agents, .code, .health, .bluetooth, .notifications: return 760
        case .todo, .dayProgress: return 720
        case .pomodoro: return 690
        }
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

/// Things the collapsed notch can show, rotating when several are live (Settings ▸ Live Activities).
public enum CollapsedActivity: String, Codable, CaseIterable, Identifiable {
    case approval, timer, media, calendar, battery, device, hud, notifications
    public var id: String { rawValue }
    public var title: String { loc(englishTitle) }
    var englishTitle: String {
        switch self {
        case .approval: return "AI approvals"
        case .timer: return "Pomodoro timer"
        case .media: return "Now Playing"
        case .calendar: return "Upcoming event"
        case .battery: return "Battery"
        case .device: return "Device connections"
        case .hud: return "Volume and brightness"
        case .notifications: return "Notifications"
        }
    }
    public var symbol: String {
        switch self {
        case .approval: return "exclamationmark.bubble"
        case .timer: return "timer"
        case .media: return "music.note"
        case .calendar: return "calendar"
        case .battery: return "battery.75percent"
        case .device: return "headphones"
        case .hud: return "speaker.wave.2"
        case .notifications: return "bell.badge"
        }
    }
}
public enum ActivityTransition: String, Codable, CaseIterable, Identifiable {
    case fade, slide, scale
    public var id: String { rawValue }
    public var title: String { loc(rawValue.capitalized) }
}
public enum ActivityRotation {
    /// Approvals and fresh device events take over; everything else rotates in the user's order.
    public static func pick(available: Set<CollapsedActivity>, order: [CollapsedActivity], time: TimeInterval, interval: TimeInterval) -> CollapsedActivity? {
        if available.contains(.approval) { return .approval }
        if available.contains(.device) { return .device }
        let rotating = order.filter(available.contains)
        guard !rotating.isEmpty else { return nil }
        let step = Int((time / max(1, interval)).rounded(.down))
        return rotating[((step % rotating.count) + rotating.count) % rotating.count]
    }
    /// Order with every activity present exactly once.
    public static func normalized(_ order: [CollapsedActivity]?) -> [CollapsedActivity] {
        var seen = Set<CollapsedActivity>()
        let saved = (order ?? []).filter { seen.insert($0).inserted }
        return saved + CollapsedActivity.allCases.filter { !seen.contains($0) }
    }
}

/// Tiles shown while dragging files over the notch (Settings ▸ Drop Actions).
public enum DropTile: String, Codable, CaseIterable, Identifiable {
    case shelf, airDrop, open, trash, zip, convert, pdf, copyTo, music, iCloud
    public var id: String { rawValue }
    public var title: String { loc(englishTitle) }
    var englishTitle: String {
        switch self {
        case .shelf: return "Shelf"
        case .airDrop: return "AirDrop"
        case .open: return "Open"
        case .trash: return "Trash"
        case .zip: return "Zip"
        case .convert: return "To JPEG"
        case .pdf: return "To PDF"
        case .copyTo: return "Copy to…"
        case .music: return "Music"
        case .iCloud: return "iCloud"
        }
    }
    public var symbol: String {
        switch self {
        case .shelf: return "tray.and.arrow.down"
        case .airDrop: return "airplayaudio"
        case .open: return "arrow.up.forward.app"
        case .trash: return "trash"
        case .zip: return "doc.zipper"
        case .convert: return "photo"
        case .pdf: return "doc.richtext"
        case .copyTo: return "folder.badge.plus"
        case .music: return "music.note"
        case .iCloud: return "icloud.and.arrow.up"
        }
    }
    public static let defaultOrder: [DropTile] = [.shelf, .airDrop, .open, .zip, .pdf, .copyTo, .iCloud, .trash]
    /// The enabled tiles in the saved order, falling back to the defaults; never empty.
    public static func visible(_ saved: [DropTile]?) -> [DropTile] {
        var seen = Set<DropTile>()
        let tiles = (saved ?? defaultOrder).filter { seen.insert($0).inserted }
        return tiles.isEmpty ? [.shelf] : tiles
    }
}

/// Hit-testing for snap zones laid out as equal tiles across the open panel.
public enum SnapZoneHit {
    /// Gap between snap tiles; the view lays tiles out with the same value.
    public static let spacing = 8.0
    public static func index(pointerX: Double, panelMinX: Double, panelWidth: Double, count: Int,
                             padding: Double = NotchLayout.sideInset, spacing: Double = SnapZoneHit.spacing) -> Int? {
        guard count > 0 else { return nil }
        let inner = panelWidth - padding * 2
        let x = pointerX - panelMinX - padding
        guard x >= 0, x <= inner else { return nil }
        let pitch = (inner + spacing) / Double(count)
        let slot = Int(x / pitch)
        // Ignore the gaps between tiles so a release there doesn't snap by surprise.
        guard slot < count, x - Double(slot) * pitch <= pitch - spacing else { return nil }
        return slot
    }
}

// MARK: Dynamic notch (compact sizing and peeks)

extension CollapsedActivity {
    /// Width of each wing beside the camera when this activity is showing, sized to its content
    /// (art and bars need little; a countdown or "Disconnected" needs more). nil is the hover hint.
    public static func wing(for activity: CollapsedActivity?) -> Double {
        switch activity {
        case .media, .hud, .notifications: return 40
        case .timer, .battery: return 66
        case .calendar: return 72
        case .approval: return 86
        case .device: return 96
        case nil: return 70
        }
    }
    /// The widest wing, which sets the collapsed window's reserved width.
    public static var maxWing: Double { ([nil] + allCases.map { Optional($0) }).map(wing(for:)).max() ?? 96 }
}

/// A short-lived card that swells out of the collapsed notch when something happens, then shrinks back.
public enum PeekKind: String, Codable, CaseIterable {
    case media, device, charging, agentDone, timer, calendar, snooze, hud, notification
    /// The live activity it belongs to; turning that activity off in Settings also silences its peeks.
    public var activity: CollapsedActivity {
        switch self {
        case .media: return .media
        case .device: return .device
        case .charging: return .battery
        case .agentDone: return .approval
        case .timer: return .timer
        case .calendar: return .calendar
        case .snooze: return .timer   // never consulted: the snooze confirmation is always shown
        case .hud: return .hud
        case .notification: return .notifications
        }
    }
    /// Seconds on screen: a glance, then gone (like the iPhone's island). Things you might act on stay a
    /// moment longer than status changes.
    public var duration: Double {
        switch self {
        case .charging: return 2
        case .media, .device: return 2.5
        case .agentDone, .timer, .snooze: return 3
        case .hud: return 1.6
        case .notification: return 4
        case .calendar: return 3.5
        }
    }
}

public enum PeekLayout {
    /// Height of the slim peek row below the menu-bar band, and its width beside the camera on each side.
    public static let height = 28.0
    public static let wing = 104.0
    /// How long a device connection or charger change stays in the collapsed wings after its peek.
    public static let transientSeconds = 3.0
    /// How long an in-app notice (e.g. "Copied to iCloud Drive") stays in the open notch.
    public static let noticeSeconds = 3.5
}

/// Apps that export their own documents to PDF for the To PDF tile, which keeps the original layout.
public enum PDFExporter: String, CaseIterable {
    case powerPoint, word, excel, pages, numbers, keynote
    public var bundleID: String {
        switch self {
        case .powerPoint: return "com.microsoft.Powerpoint"
        case .word: return "com.microsoft.Word"
        case .excel: return "com.microsoft.Excel"
        case .pages: return "com.apple.iWork.Pages"
        case .numbers: return "com.apple.iWork.Numbers"
        case .keynote: return "com.apple.iWork.Keynote"
        }
    }
    public var appName: String {
        switch self {
        case .powerPoint: return "Microsoft PowerPoint"
        case .word: return "Microsoft Word"
        case .excel: return "Microsoft Excel"
        case .pages: return "Pages"
        case .numbers: return "Numbers"
        case .keynote: return "Keynote"
        }
    }
}

/// How the To PDF tile converts one dropped file, decided from its extension and content type.
public enum PDFRoute: Equatable {
    case image, exporter(PDFExporter), richText, plain
    static let exporters: [String: PDFExporter] = [
        "ppt": .powerPoint, "pptx": .powerPoint, "pps": .powerPoint, "ppsx": .powerPoint, "pot": .powerPoint, "potx": .powerPoint,
        "doc": .word, "docx": .word, "dot": .word, "dotx": .word,
        "xls": .excel, "xlsx": .excel, "xlsm": .excel,
        "pages": .pages, "numbers": .numbers, "key": .keynote,
    ]
    /// Formats AppKit can lay out itself (Word files fall back here when Word isn't installed).
    static let richTextExtensions: Set<String> = ["rtf", "rtfd", "html", "htm", "doc", "docx", "odt", "webarchive"]
    static let plainExtensions: Set<String> = ["txt", "md", "markdown", "csv", "tsv", "log", "json", "xml", "yaml", "yml",
                                     "toml", "ini", "conf", "swift", "py", "js", "ts", "css", "sh", "c", "h", "cpp", "java", "rb", "go", "rs", "sql", "tex"]
    /// `nil` for PDFs (nothing to do) and types the tile can't handle.
    public static func of(extension ext: String, isPDF: Bool, isImage: Bool, isText: Bool, installed: (PDFExporter) -> Bool) -> PDFRoute? {
        let ext = ext.lowercased()
        if isPDF || ext == "pdf" { return nil }
        if isImage { return .image }
        if let exporter = exporters[ext], installed(exporter) { return .exporter(exporter) }
        if richTextExtensions.contains(ext) { return .richText }
        if plainExtensions.contains(ext) || isText { return .plain }
        return nil
    }
}
