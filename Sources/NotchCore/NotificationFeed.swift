import Foundation

/// A notification banner read from the screen (title, subtitle and text as shown), kept only in memory.
public struct NotificationBanner: Identifiable, Equatable {
    public var id = UUID()
    public var app: String
    public var title: String
    public var body: String
    public var date: Date
    public init(app: String, title: String, body: String, date: Date = Date()) { self.app = app; self.title = title; self.body = body; self.date = date }
    /// What identifies a delivery for de-duplication (a banner is re-announced whenever the layout changes).
    public var signature: String { "\(app)\u{1F}\(title)\u{1F}\(body)" }

    /// The banner group describes itself as "App, Title, Subtitle, Body" and holds the same texts as children.
    /// The child texts are exact; the description gives the app name in front of them.
    public static func parse(description: String, texts: [String], at date: Date = Date()) -> NotificationBanner? {
        let texts = texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let description = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !description.isEmpty else { return nil }
        var app = ""
        let joined = texts.joined(separator: ", ")
        if !texts.isEmpty, description.hasSuffix(", " + joined) { app = String(description.dropLast(joined.count + 2)) }
        else if let comma = description.firstIndex(of: ",") { app = String(description[..<comma]) }
        else { app = description }
        app = app.trimmingCharacters(in: .whitespaces)
        guard !app.isEmpty else { return nil }
        switch texts.count {
        case 0: return NotificationBanner(app: app, title: "", body: "", date: date)
        case 1: return NotificationBanner(app: app, title: texts[0], body: "", date: date)
        default: return NotificationBanner(app: app, title: texts[0], body: texts.dropFirst().joined(separator: " · "), date: date)
        }
    }
}

/// Recent banners, newest first: bounded, de-duplicated, filtered by app. Nothing here is saved to disk.
public struct NotificationFeed {
    public static let capacity = 30
    public static let duplicateWindow: TimeInterval = 10
    public private(set) var items: [NotificationBanner] = []
    public init() {}

    /// Adds a banner unless the app is switched off or the same one was just seen. Returns it when it counts.
    @discardableResult
    public mutating func add(_ banner: NotificationBanner, hiddenApps: Set<String>) -> NotificationBanner? {
        guard !hiddenApps.contains(banner.app) else { return nil }
        if items.contains(where: { $0.signature == banner.signature && banner.date.timeIntervalSince($0.date) < Self.duplicateWindow }) { return nil }
        items.insert(banner, at: 0)
        if items.count > Self.capacity { items.removeLast(items.count - Self.capacity) }
        return banner
    }
    public mutating func remove(_ id: UUID) { items.removeAll { $0.id == id } }
    public mutating func clear() { items = [] }
    /// The apps that have delivered banners (for the Settings list), most recent first.
    public var apps: [String] {
        var seen = Set<String>(); return items.map(\.app).filter { seen.insert($0).inserted }
    }
}

public enum NotificationApps {
    /// Remembers an app name in the saved list (bounded, most recent first).
    public static func remember(_ app: String, in list: [String], limit: Int = 30) -> [String] {
        Array(([app] + list.filter { $0 != app }).prefix(limit))
    }
    /// Apps to list in Settings: switched-off ones stay listed so they can be switched back on.
    public static func listed(hidden: [String], seen: [String]) -> [String] {
        var out: [String] = []
        for app in seen + hidden where !out.contains(app) { out.append(app) }
        return out
    }
}
