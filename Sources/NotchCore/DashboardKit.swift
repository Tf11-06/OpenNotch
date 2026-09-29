import Foundation

/// What a launcher button does: open an app, open a web address or file, or run a Shortcuts shortcut.
public struct LauncherItem: Codable, Equatable {
    public enum Kind: String, Codable, CaseIterable { case app, url, shortcut }
    public var kind: Kind
    /// A bundle identifier, a URL string, or a shortcut's name.
    public var value: String
    public var title: String?
    public init(kind: Kind, value: String, title: String? = nil) { self.kind = kind; self.value = value; self.title = title }

    /// Accepts only addresses that are safe to hand to the system: web pages, mail, and the app's own scheme.
    public static func safeURL(_ text: String) -> URL? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if !trimmed.contains("://"), !trimmed.hasPrefix("mailto:") { trimmed = "https://" + trimmed }
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else { return nil }
        guard ["http", "https", "mailto", "opennotch"].contains(scheme) else { return nil }
        if scheme != "mailto", (url.host ?? "").isEmpty { return nil }
        return url
    }
}

extension Preferences {
    /// The four launcher buttons: saved items where set, otherwise the app slots (with defaults filling the rest).
    public var launcherItems4: [LauncherItem] {
        var items = launcherActions ?? []
        let apps = launchers
        while items.count < 4 { items.append(LauncherItem(kind: .app, value: apps[items.count])) }
        return Array(items.prefix(4))
    }
    public mutating func setLauncher(_ item: LauncherItem, at slot: Int) {
        guard (0..<4).contains(slot) else { return }
        var items = launcherItems4; items[slot] = item; launcherActions = items
    }
}

/// The buttons that can sit in the dashboard's quick-toggle widget.
public enum QuickToggle: String, Codable, CaseIterable, Identifiable {
    case keepAwake, keepOpen, shelf, settings, darkMode, mute, sleepDisplay, screenSaver, mirror
    public var id: String { rawValue }
    public var title: String { loc(englishTitle) }
    var englishTitle: String {
        switch self {
        case .keepAwake: return "Keep Awake"
        case .keepOpen: return "Keep Notch Open"
        case .shelf: return "File Shelf"
        case .settings: return "Settings"
        case .darkMode: return "Dark Mode"
        case .mute: return "Mute"
        case .sleepDisplay: return "Sleep Display"
        case .screenSaver: return "Screen Saver"
        case .mirror: return "Mirror"
        }
    }
    public var symbol: String {
        switch self {
        case .keepAwake: return "cup.and.saucer.fill"
        case .keepOpen: return "pin.fill"
        case .shelf: return "tray.fill"
        case .settings: return "gearshape"
        case .darkMode: return "circle.lefthalf.filled"
        case .mute: return "speaker.slash.fill"
        case .sleepDisplay: return "moon.fill"
        case .screenSaver: return "sparkles.tv"
        case .mirror: return "person.crop.circle"
        }
    }
    public static let defaults: [QuickToggle] = [.keepAwake, .keepOpen, .shelf, .settings]
    public static let maxShown = 4
}

extension Preferences {
    /// One to four toggles, repaired (no duplicates, never empty).
    public var quickToggleList: [QuickToggle] {
        var seen = Set<QuickToggle>()
        let list = (quickToggles ?? QuickToggle.defaults).filter { seen.insert($0).inserted }.prefix(QuickToggle.maxShown)
        return list.isEmpty ? QuickToggle.defaults : Array(list)
    }
}

/// A short line for the dashboard: one a day, or the next one on tap. Original wording, nothing quoted.
public enum Quotes {
    public static let lines: [String] = [
        "Small steps still cover the distance.", "Start before you feel ready.", "One clear thing beats ten vague ones.",
        "Rest is part of the work.", "Done is a good place to begin improving.", "Be kind to the version of you that starts today.",
        "Make it work, then make it simple.", "Ask the simple question first.", "Momentum loves a tiny first move.",
        "Focus is choosing what to ignore.", "A calm mind ships better work.", "Good notes make a good future you.",
        "Progress rarely looks dramatic up close.", "Do the hard part while your energy is fresh.", "Finish the sentence you started.",
        "Curiosity is a fine plan.", "Patience is a kind of speed.", "Water, air, a short walk. Then continue.",
        "Clear the desk, clear the head.", "Perfect is a moving target; shipped is not.", "Work you care about deserves a good break.",
        "Today only needs your next honest step.", "Trust the routine on the slow days.", "Look up. Something far away needs your eyes.",
        "Say no once so you can say yes well.", "The best tool is the one you actually open.", "Read the error message twice.",
        "Write it down and it stops nagging.", "Enough is a real amount.", "Begin where you are.",
        "Steady beats stressed.", "A tidy plan is half the work.", "Let the easy win carry you into the hard one.",
        "Speed comes from clarity, not hurry.", "Take the scenic route for one task today.", "Your attention is worth guarding.",
        "Stretch your shoulders. Unclench your jaw.", "Learn one thing you can use by tonight.", "Try it small before you scale it.",
        "Breathe out longer than you breathe in.",
    ]
    /// The line for a day, stable through the day; `offset` steps to the next ones.
    public static func line(on date: Date, offset: Int = 0, calendar: Calendar = .current) -> String {
        let day = calendar.ordinality(of: .day, in: .year, for: date) ?? 0
        let year = calendar.component(.year, from: date)
        let index = ((day + year * 7 + offset) % lines.count + lines.count) % lines.count
        return lines[index]
    }
}

extension StatePolicy {
    /// The profile a deep link or Focus automation names (case and spacing ignored).
    public static func profile(named name: String, in profiles: [Profile]) -> Profile? {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !wanted.isEmpty else { return nil }
        return profiles.first { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == wanted }
    }
}
