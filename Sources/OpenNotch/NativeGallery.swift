import AppKit
import SwiftUI
import NotchCore

/// Captures the REAL native views with synthetic data. Never opens personal state,
/// requests permissions, calls services, or captures another application's screen.
@MainActor enum NativeGallery {
    static func capture(to directory: URL) async throws {
        guard let screen = NSScreen.main else { throw RunError.failed("UI capture requires a logged-in Mac desktop.") }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var entries: [[String: Any]] = []
        for width in [760.0, 940.0] {
            for module in Module.allCases {
                let store = fixture()
                store.selected = module; store.state.preferences.width = width
                let presentation = NotchPresentation(screen: screen)
                presentation.width = width
                presentation.contentHeight = NotchLayout.contentHeight(module: module, roomy: false, shelfEmpty: true)
                presentation.open = true
                let size = CGSize(width: width, height: presentation.envelopeHeight)
                let name = "\(module.rawValue)-\(Int(width)).png"
                entries.append(try await snapshot(NotchView(store: store, presentation: presentation), size: size, name: name, directory: directory))
            }
        }
        for variant in ["quiet", "music", "timer", "notice", "roomy", "loaded-shelf"] {
            let store = fixture(), presentation = NotchPresentation(screen: screen)
            presentation.width = 940
            presentation.open = ["notice", "roomy", "loaded-shelf"].contains(variant)
            switch variant {
            case "quiet": store.state.preferences.mediaEnabled = false
            case "music": store.media.playing = true
            case "timer": store.state.focus.toggle(at: store.now)
            case "notice": store.notice = "Timer complete · Ready for a break."
            case "roomy": store.selected = .notes; store.roomy = true
            case "loaded-shelf":
                let files = directory.appendingPathComponent("fixture-files", isDirectory: true)
                try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
                for name in ["Review notes.txt", "Release checklist.txt"] {
                    let file = files.appendingPathComponent(name)
                    try "Synthetic file for OpenNotch UI capture.\n".write(to: file, atomically: true, encoding: .utf8)
                    store.addFiles([file])
                }
            default: break
            }
            presentation.contentHeight = NotchLayout.contentHeight(module: store.selected, roomy: store.roomy, shelfEmpty: store.state.shelf.isEmpty)
            let size = CGSize(width: presentation.open ? presentation.width : presentation.closedWidth,
                              height: presentation.open ? presentation.envelopeHeight : presentation.topInset)
            entries.append(try await snapshot(NotchView(store: store, presentation: presentation), size: size, name: "state-\(variant).png", directory: directory))
        }
        for tab in 0..<5 {
            entries.append(try await snapshot(SettingsView(store: fixture(), initialTab: tab), size: CGSize(width: 720, height: 700), name: "settings-\(tab).png", directory: directory))
        }
        let data = try JSONSerialization.data(withJSONObject: ["fixtureDataOnly": true, "snapshots": entries], options: [.prettyPrinted, .sortedKeys])
        try data.write(to: directory.appendingPathComponent("manifest.json"), options: .atomic)
        let figures = entries.compactMap { entry -> String? in
            guard let file = entry["file"] as? String else { return nil }
            return "<figure><figcaption>\(file)</figcaption><a href=\"\(file)\"><img loading=\"lazy\" src=\"\(file)\" alt=\"\(file)\"></a></figure>"
        }.joined(separator: "\n")
        let html = """
        <!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>OpenNotch native UI review</title><style>body{background:#202124;color:#eee;font:15px system-ui;margin:32px}main{max-width:1100px;margin:auto}figure{margin:28px 0;padding:20px;background:#303134;border-radius:16px}figcaption{margin-bottom:16px;color:#bbb}img{max-width:100%;height:auto}a{color:inherit}</style>
        <main><h1>OpenNotch native UI review</h1><p>\(entries.count) captures using synthetic data. Click an image for full size. Check physical notch placement and hover animation in the running app.</p>\(figures)</main></html>
        """
        try html.write(to: directory.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
        print("Native UI captures saved to \(directory.path)")
    }
    private static func snapshot<V: View>(_ view: V, size: CGSize, name: String, directory: URL) async throws -> [String: Any] {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []; host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.backgroundColor = .darkGray; window.contentView = host
        window.center(); window.orderFrontRegardless()
        defer { window.orderOut(nil); window.close() }
        try await Task.sleep(nanoseconds: 250_000_000)
        host.layoutSubtreeIfNeeded(); window.displayIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw RunError.failed("Could not allocate \(name).") }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]), png.count > 64,
              bitmap.pixelsWide > 0, bitmap.pixelsHigh > 0 else { throw RunError.failed("The \(name) snapshot is empty.") }
        try png.write(to: directory.appendingPathComponent(name), options: .atomic)
        print("Captured \(name)")
        return ["file": name, "widthPoints": size.width, "heightPoints": size.height, "pixelWidth": bitmap.pixelsWide, "pixelHeight": bitmap.pixelsHigh]
    }
    private static func fixture() -> Store {
        let store = Store(inMemory: true)
        store.state.preferences.reducedMotion = true
        store.state.notes = [Note(title: "PR review queue", body: "Review the profile switcher.\nCheck keyboard navigation and the file shelf.\n\nKeep the interactions simple and predictable."), Note(title: "Project notes", body: "A few ideas worth keeping."), Note(title: "Merge checklist", body: "Tests, review, release notes.")]
        store.state.todos = [Todo(title: "Review the latest pull request"), Todo(title: "Prepare product review")]
        store.calendar.calendarGranted = true
        let start = Calendar.current.startOfDay(for: Date()).addingTimeInterval(9 * 3600)
        store.now = start.addingTimeInterval(-3600)
        store.calendar.events = [AgendaItem(id: "fixture-1", title: "Team standup", date: start, end: .distantFuture, detail: "Planning the day", calendarName: "Work", color: .systemBlue, url: nil, allDay: false), AgendaItem(id: "fixture-2", title: "Product review", date: start.addingTimeInterval(7200), end: .distantFuture, detail: "Design review", calendarName: "Work", color: .systemPurple, url: nil, allDay: false)]
        store.profileName = "Work"
        store.state.preferences.mediaEnabled = true
        store.media.title = "An afternoon playlist"; store.media.artist = "Sample track for layout testing"
        store.media.duration = 220; store.media.position = 92
        store.state.preferences.usageEnabled = true
        store.state.usage = [UsageEntry(bundleID: "com.apple.Safari", name: "Safari", seconds: 3600, switches: 12), UsageEntry(bundleID: "com.apple.Notes", name: "Notes", seconds: 1800, switches: 8)]
        store.state.health.water = 3; store.state.health.breaks = 2; store.state.health.mindfulSeconds = 120
        store.state.health.lastBreak = store.now.addingTimeInterval(-1800)
        store.system.cpu = 0.34; store.system.memory = 0.62; store.system.storage = 0.48; store.system.battery = 78
        store.devices.devices = [ConnectedDevice(id: "fixture-headphones", name: "Sample headphones", connected: true), ConnectedDevice(id: "fixture-keyboard", name: "Sample keyboard", connected: false)]
        store.weather.temperature = 21; store.weather.feelsLike = 20; store.weather.humidity = 48; store.weather.wind = 12
        store.weather.location = "Sample City"; store.weather.code = 2
        store.weather.forecast = (1...7).map { ForecastDay(id: "2026-09-\(14 + $0)", high: Double(20 + $0), low: Double(12 + $0), code: $0 % 3) }
        store.translationDraft = "A little room for your thoughts."; store.translator.output = "Un poco de espacio para tus pensamientos."
        store.state.preferences.repository = "sample/project"
        store.code.items = [PullRequest(id: 42, title: "Improve keyboard navigation", author: "sample-author", url: URL(string: "https://github.com/")!, draft: false)]
        return store
    }
}
