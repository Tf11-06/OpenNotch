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
        for module in Module.allCases {
            for preferred in module == .dashboard ? [760.0, 1000.0] : [1000.0] {
                let width = NotchLayout.width(module: module, preferred: preferred)
                let store = fixture()
                store.selected = module; store.state.preferences.width = preferred
                let presentation = NotchPresentation(screen: screen)
                presentation.width = width
                presentation.contentHeight = NotchLayout.contentHeight(module: module, roomy: false, shelfEmpty: true) + NotchLayout.belowNotch
                presentation.open = true; presentation.shrunk = false
                let size = CGSize(width: width, height: presentation.envelopeHeight)
                let name = module == .dashboard ? "dashboard-\(Int(preferred)).png" : "\(module.rawValue).png"
                entries.append(try await snapshot(NotchView(store: store, presentation: presentation), size: size, name: name, directory: directory))
            }
        }
        for variant in ["quiet", "music", "timer", "notice", "roomy", "loaded-shelf", "approval", "dashboard-custom", "dashboard-one-row", "agents-connect", "calendar-connect", "system-first-sample", "media-compact", "calendar-list", "todo-search", "todo-reminders", "agents-idle", "agents-question", "day-timeline-only", "notes-selected", "screentime-off", "drop-tiles", "drop-tiles-two-rows", "snap-zones", "calendar-month", "media-wave", "surface-glass", "surface-clear", "weather-night", "weather-rain", "weather-snow", "snap-zones-custom", "media-lyrics", "health-week", "notes-preview", "dashboard-quote", "notifications-list", "code-filter"] {
            let store = fixture(agentPreview: !["agents-connect", "quiet", "music", "timer"].contains(variant)), presentation = NotchPresentation(screen: screen)
            presentation.width = 1000
            presentation.open = !["quiet", "music", "timer", "approval"].contains(variant)
            presentation.shrunk = !presentation.open
            switch variant {
            case "quiet": store.state.preferences.mediaEnabled = false
            case "music": store.media.playing = true
            case "timer": store.state.focus.toggle(at: store.now)
            case "notice": store.notice = "Timer complete · Ready for a break."
            case "roomy": store.selected = .notes; store.roomy = true
            case "calendar-list": store.selected = .calendar; store.calendarListMode = true
            case "calendar-month": store.selected = .calendar; store.calendarMonthMode = true
            case "surface-glass": store.selected = .media; store.media.playing = true; store.state.preferences.surfaceGlass = true; store.state.preferences.glassDepth = 0.45
            case "surface-clear": store.selected = .dashboard; store.state.preferences.surfaceClear = 0.9; store.state.preferences.surfaceTint = 0.25; store.state.preferences.surfaceReach = 0.5
            case "snap-zones-custom":
                let coding = CustomSnapZone(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!, name: "Coding", x: 0, y: 0, width: 0.65, height: 1)
                let chat = CustomSnapZone(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000A2")!, name: "Chat", x: 0.65, y: 0, width: 0.35, height: 0.5)
                store.state.preferences.customSnapZones = [coding, chat]
                store.state.preferences.snapZoneLayouts = ["left", "right", "maximize", coding.zoneID, chat.zoneID]
                store.selected = .dashboard; store.snapDragging = true; store.snapHover = 3
            case "media-lyrics":
                store.selected = .media; store.media.playing = true; store.state.preferences.showLyrics = true
                store.lyrics.loadPreview(Lyrics.parse("[00:00.00] The night is young and so are we\n[00:40.00] Turn the volume up and let it play\n[01:20.00] Nothing left to say"))
            case "health-week":
                store.selected = .health; store.galleryFlags.insert("health-week")
                store.state.healthHistory = (1...6).map { back in
                    var day = HealthDay(day: Day.key(Calendar.current.date(byAdding: .day, value: -back, to: Date())!)); day.water = [8, 6, 9, 3, 8, 7][back - 1]; day.breaks = back % 4 + 2; day.mindfulSeconds = 300 * (back % 3); return day
                }
                store.state.health.water = 5
            case "notes-preview":
                store.selected = .notes; store.galleryFlags.insert("notes-preview")
                store.state.notes = [Note(title: "Launch plan", body: "# Launch plan\n\nShip **0.6** by Friday, then *breathe*.\n\n- [x] Freeze the copy\n- [ ] Record the demo\n- [ ] Write the notes\n\n> Small steps still cover the distance.\n\n```\nswift build -c release\n```")]
                store.selectedNoteID = store.state.notes.first?.id
            case "dashboard-quote":
                store.selected = .dashboard
                store.state.preferences.dashboardSlots = [.quote, .launcher, .quickToggles, .weather]
                store.state.preferences.launcherActions = [LauncherItem(kind: .app, value: "com.apple.finder"), LauncherItem(kind: .url, value: "https://example.com"), LauncherItem(kind: .shortcut, value: "Morning"), LauncherItem(kind: .app, value: "com.apple.Notes")]
                store.state.preferences.quickToggles = [.darkMode, .mute, .sleepDisplay, .mirror]
            case "notifications-list":
                store.selected = .notifications; store.state.preferences.notificationsEnabled = true
                let now = Date()
                store.notifications.loadPreview([NotificationBanner(app: "Messages", title: "Ana", body: "Are we still on for lunch at noon?", date: now.addingTimeInterval(-40)),
                                                  NotificationBanner(app: "Calendar", title: "Design review", body: "Starts in 10 minutes", date: now.addingTimeInterval(-600)),
                                                  NotificationBanner(app: "Mail", title: "Weekly report", body: "Numbers are attached.", date: now.addingTimeInterval(-3600))])
            case "code-filter":
                store.selected = .code; store.state.preferences.codeFilter = .review
            case "weather-night": store.selected = .weather; store.weather.isDay = false; store.weather.code = 0
            case "weather-rain": store.selected = .weather; store.weather.code = 63
            case "weather-snow": store.selected = .weather; store.weather.code = 73; store.weather.isDay = true
            case "media-wave": store.selected = .media; store.media.playing = true; store.state.preferences.mediaVisualizer = "wave"
            case "snap-zones": store.selected = .dashboard; store.snapDragging = true; store.snapHover = 1
            case "drop-tiles": store.selected = .shelf
            case "drop-tiles-two-rows": store.selected = .shelf; store.state.preferences.dropTiles = DropTile.allCases; store.state.preferences.dropTileRows = 2
            case "notes-selected": store.selected = .notes; store.selectedNoteID = store.state.notes.first?.id
            case "screentime-off": store.selected = .screenTime; store.state.preferences.usageEnabled = false
            case "agents-question": store.selected = .agents; store.agents.loadPreview(permission: false); store.agents.questions = [AgentQuestion(sessionID: "a", project: "HD-Adjustment-App", agent: .claude, received: Date())]
            case "agents-idle": store.selected = .agents; store.agents.loadPreview(permission: false)
            case "day-timeline-only": store.selected = .dayProgress; store.dayTimelineOnly = true
            case "todo-reminders": store.selected = .todo; store.taskSource = 1
            case "todo-search": store.selected = .todo; store.searching = true; store.searchQuery = "review"
            case "media-compact": store.selected = .media; store.mediaCompact = true; store.media.playing = true
            case "dashboard-custom":
                store.state.preferences.dashboardSlots = [.nowPlaying, .weather, .agents, .dayProgress, .todo, .system, .pomodoro, .quickToggles]
                store.media.playing = true
            case "dashboard-one-row":
                store.state.preferences.dashboardSlots = [.upNext, .nowPlaying, .pomodoro, .agents]; store.state.preferences.dashboardTwoRows = false
            case "agents-connect": store.selected = .agents
            case "calendar-connect":
                store.selected = .calendar; store.calendar.calendarGranted = false
                store.calendar.message = "See today's events here. Connect, or enable OpenNotch in System Settings → Privacy & Security."
            case "system-first-sample":
                store.selected = .system; store.system.cores = []; store.system.networkIn = 0; store.system.diskRead = 0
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
            if variant.hasSuffix("-connect") || variant.hasPrefix("system-") || variant.hasPrefix("media-") || variant.hasPrefix("surface-") || variant.hasPrefix("weather-") || variant.hasPrefix("snap-zones") || variant == "media-lyrics" || variant == "calendar-list" || variant.hasPrefix("todo-") || variant.hasPrefix("agents-") || variant.hasPrefix("day-") || variant.hasPrefix("notes-") || variant.hasPrefix("screentime-") || variant.hasPrefix("drop-") || variant == "snap-zones" || variant == "calendar-month" { presentation.width = NotchLayout.width(module: store.selected, preferred: 1000) }
            presentation.contentHeight = NotchLayout.contentHeight(module: store.selected, roomy: store.roomy, shelfEmpty: store.state.shelf.isEmpty, dashboardRows: store.state.preferences.dashboardRows, mediaCompact: store.mediaCompact) + NotchLayout.belowNotch
            if !presentation.open {
                // The view reports its activity after the first render; set it up front for the snapshot.
                presentation.activity = ["music": .media, "timer": .timer, "approval": .approval][variant]
            }
            let size = CGSize(width: presentation.open ? presentation.width : presentation.closedWidth,
                              height: presentation.open ? presentation.envelopeHeight : presentation.topInset)
            entries.append(try await snapshot(NotchView(store: store, presentation: presentation, previewDragging: variant.hasPrefix("drop-")), size: size, name: "state-\(variant).png", directory: directory))
        }
        // Peek cards, as they swell out of the collapsed notch.
        let peeks: [(String, Peek)] = [
            ("media", Peek(kind: .media, title: "An afternoon playlist", subtitle: "Sample track for layout testing", symbol: "music.note", tint: .systemPink)),
            ("device", Peek(kind: .device, title: "AirPods Pro", subtitle: "L 92% · R 88% · Case 61%", symbol: "airpodspro", accent: true)),
            ("device-low", Peek(kind: .device, title: "Magic Keyboard", subtitle: "Low battery · 17%", symbol: "battery.25percent", tint: .systemOrange, level: 17)),
            ("charging", Peek(kind: .charging, title: "Charging", subtitle: "Power adapter connected", symbol: "bolt.fill", tint: .systemGreen)),
            ("agent", Peek(kind: .agentDone, title: "Codex finished", subtitle: "OpenNotch", symbol: "checkmark.circle.fill", accent: true)),
            ("calendar", Peek(kind: .calendar, title: "Team standup", subtitle: "Starts in 5m", symbol: "calendar", tint: .systemRed)),
            ("volume", Peek(kind: .hud, title: "Volume", subtitle: "", symbol: "speaker.wave.2.fill", hud: 0.62)),
            ("brightness", Peek(kind: .hud, title: "Brightness", subtitle: "", symbol: "sun.max.fill", hud: 0.85)),
            ("notification", Peek(kind: .notification, title: "Messages", subtitle: "Ana · Lunch at noon?", symbol: "bell.badge.fill", tint: .systemRed)),
        ]
        for (name, peek) in peeks {
            let store = fixture(agentPreview: false), presentation = NotchPresentation(screen: screen)
            if peek.kind == .media { store.media.playing = true; presentation.activity = .media }
            store.peek = peek; presentation.peeking = true; presentation.shrunk = true
            let size = CGSize(width: presentation.peekWidth, height: presentation.topInset + presentation.peekHeight)
            entries.append(try await snapshot(NotchView(store: store, presentation: presentation), size: size, name: "peek-\(name).png", directory: directory))
        }
        for tab in 0..<16 {
            entries.append(try await snapshot(SettingsView(store: fixture(), initialTab: tab), size: CGSize(width: 980, height: 700), name: "settings-\(tab).png", directory: directory))
        }
        let eyeModel = EyeBreakModel(); eyeModel.total = 20; eyeModel.remaining = 14
        entries.append(try await snapshot(EyeBreakView(model: eyeModel, reduceMotion: true) {}.environment(\.colorScheme, .dark), size: CGSize(width: 900, height: 560), name: "eye-break.png", directory: directory))
        entries.append(try await snapshot(ZStack { Color(white: 0.12); SnapZoneEditor(store: fixture()) }.environment(\.colorScheme, .dark), size: CGSize(width: 420, height: 330), name: "snap-zone-editor.png", directory: directory))
        // One non-default accent, to check every control follows the palette.
        let accentStore = fixture(); accentStore.state.preferences.accent = AccentPalette.amber.rawValue
        entries.append(try await snapshot(SettingsView(store: accentStore, initialTab: 5), size: CGSize(width: 980, height: 700), name: "settings-accent-amber.png", directory: directory))
        let accentPresentation = NotchPresentation(screen: screen); accentPresentation.open = true; accentPresentation.shrunk = false
        accentPresentation.width = NotchLayout.width(module: .todo, preferred: accentStore.state.preferences.width)
        accentPresentation.contentHeight = NotchLayout.contentHeight(module: .todo, roomy: false, shelfEmpty: true, dashboardRows: accentStore.state.preferences.dashboardRows, mediaCompact: false) + NotchLayout.belowNotch
        accentStore.selected = .todo
        entries.append(try await snapshot(NotchView(store: accentStore, presentation: accentPresentation), size: CGSize(width: accentPresentation.width, height: accentPresentation.envelopeHeight), name: "state-accent-amber.png", directory: directory))
        accentStore.state.preferences.accent = nil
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
    private static func fixture(agentPreview: Bool = true) -> Store {
        let store = Store(inMemory: true)
        store.state.preferences.reducedMotion = true
        store.state.notes = [Note(title: "PR review queue", body: "Review the profile switcher.\nCheck keyboard navigation and the file shelf.\n\nKeep the interactions simple and predictable."), Note(title: "Project notes", body: "A few ideas worth keeping."), Note(title: "Merge checklist", body: "Tests, review, release notes.")]
        store.calendar.calendarGranted = true
        let start = Calendar.current.startOfDay(for: Date()).addingTimeInterval(9 * 3600)
        store.state.todos = [Todo(title: "Review the latest pull request", due: start.addingTimeInterval(10.5 * 3600)),
                             Todo(title: "Prepare product review", due: start.addingTimeInterval(2 * 86_400)), Todo(title: "Water the plants")]
        store.now = start.addingTimeInterval(-3600)
        store.calendar.events = [AgendaItem(id: "fixture-1", title: "Team standup", date: start, end: start.addingTimeInterval(1800), detail: "Room 201", calendarName: "Work", color: .systemRed, url: nil, allDay: false, recurring: true), AgendaItem(id: "fixture-2", title: "Product review", date: start.addingTimeInterval(7200), end: start.addingTimeInterval(10800), detail: "Studio B", calendarName: "Work", color: .systemPurple, url: nil, allDay: false)]
        store.profileName = "Work"
        store.state.preferences.mediaEnabled = true
        store.state.preferences.customSnapZones = [CustomSnapZone(name: "Coding", x: 0, y: 0, width: 0.65, height: 1), CustomSnapZone(name: "Chat", x: 0.65, y: 0, width: 0.35, height: 0.5)]
        store.state.preferences.shortcuts = ["nextModule": Shortcut(keyCode: 124, modifiers: Shortcut.control | Shortcut.option), "snooze": Shortcut(keyCode: 1, modifiers: Shortcut.control | Shortcut.option)]
        store.state.preferences.mediaSeenApps = ["com.apple.Music", "com.google.Chrome", "com.apple.Safari"]; store.state.preferences.mediaHiddenApps = ["com.google.Chrome"]
        store.media.title = "An afternoon playlist"; store.media.artist = "Sample track for layout testing"
        store.media.duration = 220; store.media.position = 92
        store.system.temperature = 46; store.system.hottest = 58
        store.media.album = "Sample album"; store.media.hasTrack = true
        // A colorful sample cover, so the captures show how the player takes on the artwork's colors.
        store.media.artwork = NSImage(size: NSSize(width: 120, height: 120), flipped: false) { rect in
            NSGradient(colors: [NSColor(red: 0.95, green: 0.35, blue: 0.45, alpha: 1), NSColor(red: 0.35, green: 0.3, blue: 0.9, alpha: 1)])?.draw(in: rect, angle: 60)
            NSColor(red: 1, green: 0.8, blue: 0.3, alpha: 1).setFill(); NSBezierPath(ovalIn: NSRect(x: 60, y: 10, width: 50, height: 50)).fill()
            return true
        }
        store.state.preferences.usageEnabled = true
        store.state.usage = [UsageEntry(bundleID: "com.apple.Safari", name: "Safari", seconds: 3600, switches: 12), UsageEntry(bundleID: "com.apple.Notes", name: "Notes", seconds: 1800, switches: 8)]
        store.state.health.water = 3; store.state.health.breaks = 2; store.state.health.mindfulSeconds = 120
        store.state.health.lastBreak = store.now.addingTimeInterval(-1800)
        store.system.cpu = 0.34; store.system.memory = 0.62; store.system.storage = 0.48; store.system.battery = 78
        store.devices.devices = [ConnectedDevice(id: "aa-aa-aa-aa-aa-01", name: "Sample AirPods Pro", connected: true), ConnectedDevice(id: "aa-aa-aa-aa-aa-02", name: "Sample Magic Keyboard", connected: true), ConnectedDevice(id: "aa-aa-aa-aa-aa-03", name: "Sample headphones", connected: false)]
        store.devices.loadPreview(["aaaaaaaaaa01": DeviceBattery(left: 92, right: 88, caseLevel: 61), "aaaaaaaaaa02": DeviceBattery(main: 17)])
        store.weather.temperature = 21; store.weather.feelsLike = 20; store.weather.humidity = 48; store.weather.wind = 12
        store.weather.location = "Sample City"; store.weather.code = 2
        store.state.preferences.weatherPlace = WeatherPlace(name: "Sample City", latitude: 0, longitude: 0)
        store.weather.forecast = (1...7).map { ForecastDay(id: "2026-09-\(14 + $0)", high: Double(20 + $0), low: Double(12 + $0), code: $0 % 3) }
        let codes = [2, 2, 3, 61, 61, 3, 1, 0], rain = [0, 5, 30, 70, 55, 10, 0, 0]
        var hours: [ForecastHour] = []
        for index in 0..<8 {
            let label = index == 0 ? "Now" : "\((2 + index) % 12 + 1) PM"
            hours.append(ForecastHour(time: "h\(index)", label: label, temperature: Double(21 - index / 2), code: codes[index], isDay: index < 5, precipitation: rain[index]))
        }
        store.weather.hourly = hours
        store.translationDraft = "A little room for your thoughts."; store.translator.output = "Un poco de espacio para tus pensamientos."
        store.state.preferences.repository = "sample/project"
        let sample = URL(string: "https://github.com/")!
        store.code.loadPreview([CodeItem(id: "1", reference: "#42", title: "Improve keyboard navigation", author: "sample-author", url: sample, source: "sample/project"),
                            CodeItem(id: "2", reference: "!7", title: "Draft: tidy the sidebar", author: "amy", url: sample, draft: true, source: "team/app"),
                            CodeItem(id: "jira-APP-12", reference: "APP-12", title: "Crash when the window is resized", author: "Me", url: sample, status: "In Progress", source: "Jira")])
        if agentPreview { store.agents.loadPreview() }
        store.system.cores = (0..<12).map { Double(($0 * 37) % 90) / 100 + 0.05 }
        store.system.cpuUser = 0.24; store.system.cpuSystem = 0.10; store.system.gpu = 0.42; store.system.memoryUsedBytes = 12.1e9; store.system.swapUsedBytes = 1.2e9; store.system.swapTotalBytes = 3e9
        store.system.networkIn = 526_000; store.system.networkOut = 240_000; store.system.diskRead = 430_000; store.system.diskWrite = 3_900_000
        store.system.storageFreeBytes = 647e9; store.system.batteryMinutes = 1200
        return store
    }
}
