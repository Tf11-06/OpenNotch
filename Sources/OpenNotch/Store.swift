import AppKit
import Combine
import NotchCore
import UserNotifications
import UniformTypeIdentifiers

@MainActor final class Store: ObservableObject {
    @Published var state: SavedState {
        didSet {
            scheduleSave()
            if state.preferences.accent != oldValue.preferences.accent || state.preferences.accentCustom != oldValue.preferences.accentCustom { Theme.apply(accent: state.preferences.accent, custom: state.preferences.accentCustom) }
            syncMediaFilter()
            if persistent, state.preferences.notificationsEnabled != oldValue.preferences.notificationsEnabled { notifications.sync(enabled: state.preferences.notificationsEnabled ?? false) }
            if persistent, state.preferences.replaceSystemHUD != oldValue.preferences.replaceSystemHUD { hud.sync(enabled: state.preferences.replaceSystemHUD ?? false) }
            if state.preferences.language != oldValue.preferences.language { Localizer.apply(state.preferences.language) }
        }
    }
    @Published var selected: Module = .dashboard { didSet { if selected != oldValue { searching = false; searchQuery = ""; now = Date(); if mirrorOn { mirrorOn = false }; if selected == .screenTime { commitUsage() } } } }
    /// Header search for the current module (Calendar, Todo and Notes); cleared when switching modules.
    @Published var searching = false
    @Published var searchQuery = ""
    @Published var calendarListMode = false
    @Published var calendarMonthMode = false
    @Published var pomodoroEditing = false
    @Published var dayTimelineOnly = false
    @Published var notesTrash = false
    @Published var notesListHidden = false
    @Published var notesLargeText = false
    @Published var usageSidebarHidden = false
    @Published var translationSource = "Auto"
    @Published var now = Date()
    @Published var notice: String?
    @Published var pinned = false
    /// Shortcuts macOS refused to register (already taken by another app).
    @Published var shortcutIssues = Set<ShortcutAction>()
    /// Result of the last update check (Settings > General > Updates); nil until one has run this session.
    @Published private(set) var updateOutcome: UpdateCheck.Outcome?
    @Published private(set) var checkingForUpdate = false
    /// A shortcut is being recorded in Settings: global shortcuts stay quiet meanwhile.
    var recordingShortcut = false
    /// Snoozed: no peeks and no hover-opening until then (a click still opens the notch).
    @Published private(set) var snoozedUntil: Date?
    var snoozed: Bool { snoozedUntil.map { $0 > Date() } ?? false }
    static let snoozeSeconds: TimeInterval = 3600
    @Published var roomy = false
    /// Weather forecast strip: false = next hours, true = next days.
    @Published var weatherDaily = false
    @Published var mediaCompact = false
    /// Drag-to-snap: zones are showing, and which one the pointer is over.
    @Published var snapDragging = false
    @Published var snapHover: Int?
    /// The zones shown while dragging: the chosen built-in layouts (six by default), then the user's own.
    var snapZones: [SnapZone] {
        let saved = state.preferences.snapZoneLayouts ?? []
        let builtIn = SnapLayout.allCases.filter { saved.contains($0.rawValue) }
        let custom = (state.preferences.customSnapZones ?? []).filter { $0.isValid && saved.contains($0.zoneID) }
        return (builtIn.isEmpty && custom.isEmpty ? SnapService.defaultZones : builtIn).map(SnapZone.init) + custom.map(SnapZone.init)
    }
    @Published var selectedNoteID: UUID?
    @Published var taskDraft = ""
    @Published var taskSource = 0
    @Published var calendarDay = Calendar.current.startOfDay(for: Date()) { didSet { calendar.browse(around: calendarDay) } }
    /// Incremented by the header's add button; TodoView focuses its field when it changes.
    @Published var taskFieldRequest = 0
    @Published var reminderListID = ""
    @Published var shelfBusy = false
    @Published var translationDraft = ""
    @Published var translationLanguage = "Spanish"
    @Published var translationCloud = false
    @Published var translationCloudModel = "gpt-4.1-mini"
    @Published private(set) var awakeEnabled = false
    /// Shown under the note editor. Kept in its own object: publishing it from Store re-rendered the whole
    /// notch twice per save ("Saving…", then "Saved").
    let saveIndicator = SaveIndicator()
    private(set) var saveStatus: String {
        get { saveIndicator.status }
        set { if saveIndicator.status != newValue { saveIndicator.status = newValue } }
    }
    @Published var isExpanded = false { didSet { if isExpanded && !oldValue { now = Date(); if selected == .screenTime { commitUsage() } }; if !isExpanded && mirrorOn { mirrorOn = false } } }
    @Published var isSleeping = false
    @Published var profileName = "Custom"
    @Published var activeProfileID: UUID?
    @Published var healthSessionStart: Date?
    let eyeOverlay = EyeBreakOverlay()
    private var eyeClock = EyeBreakClock(interval: 0)
    @Published var healthSessionMindful = true
    var showSettings: (() -> Void)?
    var setExpanded: ((Bool) -> Void)?
    let calendar: CalendarService
    let media = MediaService()
    let system = SystemService()
    let weather = WeatherService()
    let devices = BluetoothService()
    let lyrics = LyricsService()
    let mirror = MirrorService()
    /// The camera mirror is showing on the dashboard. It turns itself off when the notch closes or you leave the dashboard.
    @Published var mirrorOn = false { didSet { if mirrorOn { mirror.start() } else { mirror.stop() } } }
    /// Created on first use, so the location manager exists only for people who follow their location.
    private(set) lazy var location = LocationService()
    let code = CodeService()
    let translator = TranslationService()
    let snap = SnapService()
    let agents = AgentService()
    private let stateURL: URL
    private let persistent: Bool
    private var saveJob: DispatchWorkItem?
    private var tickTimer: Timer?
    private var sampleCount = 0
    private var lastSample = Date()
    private var previousApp: String?
    /// Screen Time samples not yet in `state.usage` (see `commitUsage`).
    private var usageLedger = UsageLedger()
    private var lastScheduledProfile: UUID?
    private var keepAwake: Process?
    private var noticeGeneration = UUID()
    private var ioFailed = false
    private var storageWritable = true
    private var agentRelay: AnyCancellable?
    private(set) lazy var hud = HUDService(store: self)
    let notifications = NotificationService()
    /// Initial view state for the capture gallery ("health-week", "notes-preview"); unused at runtime.
    var galleryFlags: Set<String> = []
    /// The note editor that last had the selection (see `trackEditors`).
    weak var lastEditor: NSTextView?
    var isPreview: Bool { !persistent }

    init(inMemory: Bool = false) {
        persistent = !inMemory
        calendar = CalendarService(loadOnInit: !inMemory)
        // OPENNOTCH_STATE_DIR points a test run at a scratch folder, leaving the real saved data alone.
        let directory = ProcessInfo.processInfo.environment["OPENNOTCH_STATE_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("OpenNotch", isDirectory: true)
        stateURL = directory.appendingPathComponent("state.json")
        if inMemory { state = SavedState(); saveStatus = "Preview data"; return }
        var initial = SavedState()
        var loadError: String?
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: stateURL.path) {
                do {
                    initial = try JSONDecoder().decode(SavedState.self, from: Data(contentsOf: stateURL))
                    guard initial.version == 1 else { throw RunError.failed("This saved-state version needs a different app version.") }
                }
                catch {
                    // Preserve the original if a future schema or corrupt file cannot be read.
                    let backup = directory.appendingPathComponent("state-unreadable-\(UUID().uuidString).json")
                    try FileManager.default.copyItem(at: stateURL, to: backup)
                    initial = SavedState()
                    loadError = "Saved data could not be read. A backup was kept in Application Support/OpenNotch."
                }
            }
        } catch {
            storageWritable = false
            loadError = "Storage recovery failed. Existing data has been left untouched; saving is paused until you fix storage and restart. \(error.localizedDescription)"
        }
        StatePolicy.normalize(&initial)
        state = initial
        Theme.apply(accent: initial.preferences.accent, custom: initial.preferences.accentCustom)
        selected = initial.preferences.modules.contains(initial.preferences.defaultModule) ? initial.preferences.defaultModule : .dashboard
        notice = loadError
        if !storageWritable { saveStatus = "Saving paused: storage recovery failed" }
        tickTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        tickTimer?.tolerance = 0.25
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.isSleeping = true; self?.commitUsage(); self?.flush() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.isSleeping = false; self?.lastSample = Date(); self?.tick(); self?.calendar.refreshIfNeeded() }
        }
        agents.onPermission = { [weak self] in
            guard let self, self.enabled.contains(.agents), !self.notchHidden else { return false }
            self.select(.agents); return true
        }
        // Connecting an agent turns Agentic Coding on, so its approvals always have somewhere to appear.
        agents.onConnect = { [weak self] in
            guard let self, !self.state.preferences.modules.contains(.agents) else { return }
            // An empty list means "Dashboard only"; keep that when adding Agentic Coding.
            if self.state.preferences.modules.isEmpty { self.state.preferences.modules = [.dashboard] }
            self.state.preferences.modules.append(.agents)
        }
        agents.start()
        // Views outside Agentic Coding only need a summary of agent state (pending approvals, active count,
        // connection). Relay a change only when that summary changes, not on every hook event while an
        // agent works; AgentsView observes the service directly for the details.
        agentRelay = agents.objectWillChange
            .receive(on: DispatchQueue.main)
            .compactMap { [weak self] _ -> String? in
                guard let agents = self?.agents else { return nil }
                return "\(agents.permissions.count)|\(agents.activeCount)|\(agents.hooksInstalled)|\(agents.codexHooksInstalled)|\(agents.cursorHooksInstalled)|\(agents.cursorAvailable)|\(agents.listening)|\(agents.error ?? "")|\(agents.recent.count)"
            }
            .removeDuplicates()
            .sink { [weak self] _ in self?.objectWillChange.send() }
        tick()
    }
    /// The notch was hidden from the menu bar; approvals then go back to the agent's own prompt.
    var notchHidden = false
    var enabled: [Module] { state.preferences.modules.isEmpty ? [.dashboard] : state.preferences.modules }

    // MARK: Peeks
    @Published var peek: Peek?
    private var peekTask: Task<Void, Never>?
    private var peekWatchers = Set<AnyCancellable>()
    private var peekedEvents = Set<String>()
    private var agentStatus: [String: AgentStatus] = [:]
    private let launchedAt = Date()
    /// Swell the collapsed notch into a card for a moment. Skipped while open, in the first seconds after
    /// launch (services report their initial state then), and when peeks or that activity are off.
    @discardableResult
    func showPeek(_ kind: PeekKind, _ title: String, _ subtitle: String, symbol: String, tint: NSColor? = nil, accent: Bool = false, level: Int? = nil, force: Bool = false) -> Bool {
        guard force || !snoozed, state.preferences.peeksEnabled ?? true, !isExpanded, (force || Date().timeIntervalSince(launchedAt) > 4),
              force || !(state.preferences.activityDisabled ?? []).contains(kind.activity) else { return false }
        peek = Peek(kind: kind, title: title, subtitle: subtitle, symbol: symbol, tint: tint, accent: accent, level: level)
        peekTask?.cancel()
        peekTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(kind.duration * 1_000_000_000))
            if !Task.isCancelled { self?.peek = nil }
        }
        return true
    }
    /// Banners from Notification Center (Settings > Notifications): a peek with the sender's icon, and a list in the module.
    func wireNotifications() {
        notifications.hiddenApps = { [weak self] in Set(self?.state.preferences.notificationHiddenApps ?? []) }
        notifications.onApp = { [weak self] app in
            guard let self, !(self.state.preferences.notificationSeenApps ?? []).contains(app) else { return }
            self.state.preferences.notificationSeenApps = NotificationApps.remember(app, in: self.state.preferences.notificationSeenApps ?? [])
        }
        notifications.onBanner = { [weak self] banner in
            guard let self else { return }
            let showText = self.state.preferences.notificationShowText ?? true
            let detail = showText ? [banner.title, banner.body].filter { !$0.isEmpty }.joined(separator: " · ") : ""
            if self.showPeek(.notification, banner.app, detail, symbol: "bell.badge.fill", tint: .systemRed) { self.peek?.icon = self.notifications.icon(for: banner.app) }
        }
        notifications.sync(enabled: state.preferences.notificationsEnabled ?? false)
    }
    /// Volume or brightness changed: one slim card that updates in place while the keys are held.
    func showHUD(symbol: String, title: String, level: Double) {
        guard !isExpanded, !notchHidden, state.preferences.peeksEnabled ?? true, !(state.preferences.activityDisabled ?? []).contains(.hud) else { return }
        if var current = peek, current.kind == .hud {
            current.symbol = symbol; current.title = title; current.hud = level; peek = current
            peekTask?.cancel()
            peekTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(PeekKind.hud.duration * 1_000_000_000))
                if !Task.isCancelled { self?.peek = nil }
            }
            return
        }
        if showPeek(.hud, title, "", symbol: symbol, force: true) { peek?.hud = level }
    }
    func clearPeek() { peekTask?.cancel(); if peek != nil { peek = nil } }
    /// Where a click on a peek goes.
    func openPeek() {
        guard let kind = peek?.kind else { return }
        if kind == .notification, notifications.openLatest() { clearPeek(); return }
        let module: Module = [.media: .media, .device: .bluetooth, .charging: .system, .agentDone: .agents, .timer: .pomodoro, .calendar: .calendar, .snooze: .dashboard, .hud: .dashboard, .notification: .notifications][kind] ?? .dashboard
        if enabled.contains(module) { select(module) } else { setExpanded?(true) }
    }
    private func watchForPeeks() {
        media.$title.removeDuplicates().dropFirst().sink { [weak self] title in
            // Title publishes before the playing flag settles; read both a turn later.
            DispatchQueue.main.async {
                guard let self, self.state.preferences.mediaEnabled, self.media.playing, self.media.hasTrack else { return }
                self.showPeek(.media, title, self.media.artist, symbol: "music.note", tint: .systemPink)
            }
        }.store(in: &peekWatchers)
        devices.$lastEvent.compactMap { $0 }.sink { [weak self] event in
            guard let self else { return }
            let battery = event.connected ? self.devices.battery(address: event.address) : nil
            self.showPeek(.device, event.name, battery?.summary ?? (event.connected ? "Connected" : "Disconnected"),
                          symbol: BluetoothView.symbol(event.name, buds: battery?.hasBuds ?? false), accent: event.connected)
        }.store(in: &peekWatchers)
        // Levels arrive a moment after the connect peek appears: fill them into the same peek (no re-animation).
        devices.$batteries.sink { [weak self] batteries in
            guard let self, let event = self.devices.lastEvent, event.connected, self.peek?.kind == .device, self.peek?.title == event.name,
                  let battery = batteries[event.address] else { return }
            self.peek?.subtitle = battery.summary
            self.peek?.symbol = BluetoothView.symbol(event.name, buds: battery.hasBuds)
        }.store(in: &peekWatchers)
        devices.$lowBattery.compactMap { $0 }.sink { [weak self] low in
            self?.showPeek(.device, low.name, loc("Low battery · %d%%", low.battery.lowest ?? 0), symbol: "battery.25percent", tint: .systemOrange, level: low.battery.lowest)
        }.store(in: &peekWatchers)
        system.$chargingChangedAt.compactMap { $0 }.sink { [weak self] _ in
            guard let self else { return }
            let charging = self.system.charging
            self.showPeek(.charging, charging ? "Charging" : "On battery", charging ? "Power adapter connected" : "Power adapter disconnected",
                          symbol: charging ? "bolt.fill" : "battery.75percent", tint: charging ? .systemGreen : nil, level: charging ? nil : self.system.battery)
        }.store(in: &peekWatchers)
        agents.$sessions.sink { [weak self] sessions in
            guard let self else { return }
            for session in sessions where session.status == .idle && self.agentStatus[session.id] == .working && !session.detail.hasPrefix("Denied") {
                self.showPeek(.agentDone, loc("%@ finished", session.agent.title), session.project, symbol: "checkmark.circle.fill", accent: true)
            }
            self.agentStatus = Dictionary(sessions.map { ($0.id, $0.status) }, uniquingKeysWith: { $1 })
        }.store(in: &peekWatchers)
    }
    private func peekUpcomingEvent(at now: Date) {
        // Marked as seen only once it actually showed (not while the notch happened to be open).
        guard let event = calendar.events.first(where: { !$0.allDay && $0.date > now && $0.date.timeIntervalSince(now) <= 5 * 60 && !peekedEvents.contains($0.id) }) else { return }
        if showPeek(.calendar, event.title, loc("Starts in %@", durationText(event.date.timeIntervalSince(now))), symbol: "calendar", tint: event.color) { peekedEvents.insert(event.id) }
    }
    func select(_ module: Module) { selected = module; setExpanded?(true) }
    /// The current module's content scrolls sideways (a full Shelf, the Bluetooth device row).
    var scrollsHorizontally: Bool { (selected == .shelf && !state.shelf.isEmpty) || selected == .bluetooth }
    /// Next or previous module in rail order, wrapping at the ends (two-finger swipe).
    /// Toggles the one-hour snooze, confirming with a peek (the one peek a snooze allows).
    func toggleSnooze() {
        if snoozed { snoozedUntil = nil; showPeek(.snooze, "Snooze off", "Peeks and hover-opening are back", symbol: "moon.zzz", accent: true, force: true) }
        else {
            showPeek(.snooze, "Snoozed for an hour", "No peeks or hover-opening", symbol: "moon.zzz.fill", accent: true, force: true)
            snoozedUntil = Date().addingTimeInterval(Self.snoozeSeconds)
        }
    }
    /// Asks GitHub for the latest release. Only ever runs from the opt-in daily check or the "Check Now" button.
    func checkForUpdate() {
        guard persistent, !checkingForUpdate else { return }
        checkingForUpdate = true
        let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        Task {
            var request = URLRequest(url: UpdateCheck.endpoint)
            request.timeoutInterval = 15
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("OpenNotch/\(current)", forHTTPHeaderField: "User-Agent")
            request.cachePolicy = .reloadIgnoringLocalCacheData
            var outcome = UpdateCheck.Outcome.failed
            if let (data, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse {
                outcome = UpdateCheck.outcome(json: (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], statusCode: http.statusCode, current: current)
            }
            checkingForUpdate = false
            updateOutcome = outcome
            // A failed check (offline) is retried on the next pass instead of waiting a day.
            if outcome != .failed { state.preferences.lastUpdateCheck = Date() }
            if case .available(let release) = outcome, state.preferences.checkForUpdates ?? false { tell(loc("%@ is available. See Settings > General > Updates.", release.name)) }
        }
    }
    func selectAdjacent(_ step: Int) {
        let modules = enabled
        guard modules.count > 1 else { return }
        let index = modules.firstIndex(of: selected) ?? 0
        selected = modules[(index + step + modules.count) % modules.count]
    }
    func tell(_ message: String) {
        notice = loc(message)
        let generation = UUID(); noticeGeneration = generation
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(PeekLayout.noticeSeconds * 1_000_000_000))
            if self?.noticeGeneration == generation { self?.notice = nil }
        }
    }
    private func scheduleSave() {
        guard persistent, storageWritable else { return }
        saveJob?.cancel()
        saveStatus = "Saving…"
        let job = DispatchWorkItem { [weak self] in self?.saveInBackground() }
        saveJob = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: job)
    }
    /// Saves run in order on one background queue, so encoding and disk writes never hold up the notch or typing.
    private let saveQueue = DispatchQueue(label: "OpenNotch.save", qos: .utility)
    private var saveGeneration = 0
    /// The bytes last written to state.json, so an unchanged state isn't rewritten.
    private let lastSaved = SavedBytes()
    /// Saved state is private to this user (0600), whether it's the live file or an exported backup.
    private nonisolated static func encode(_ state: SavedState) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(state)
    }
    private nonisolated static func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    private func writeState(to url: URL) throws { try Self.write(Self.encode(state), to: url) }
    /// Runs on `saveQueue`.
    private nonisolated func persist(_ snapshot: SavedState, to url: URL) -> Error? {
        do {
            let data = try Self.encode(snapshot)
            if data == lastSaved.data, FileManager.default.fileExists(atPath: url.path) { return nil }
            try Self.write(data, to: url)
            lastSaved.data = data
            return nil
        } catch { return error }
    }
    private func saveInBackground() {
        guard persistent, storageWritable else { return }
        saveJob?.cancel(); saveJob = nil
        saveGeneration += 1
        let generation = saveGeneration, snapshot = state, url = stateURL
        saveQueue.async { [weak self] in
            guard let self else { return }
            let failure = self.persist(snapshot, to: url)
            Task { @MainActor in self.finishSave(failure, generation: generation) }
        }
    }
    /// Saves now and waits for the write (quit, sleep, relaunch).
    func flush() {
        guard persistent, storageWritable else { return }
        saveJob?.cancel(); saveJob = nil
        saveGeneration += 1
        let snapshot = state, url = stateURL
        let failure = saveQueue.sync { persist(snapshot, to: url) }
        finishSave(failure, generation: saveGeneration)
    }
    private func finishSave(_ failure: Error?, generation: Int) {
        // A newer save has run or is on its way; it reports for itself. (A background save that finishes while
        // `flush` waits on the queue reports after the flush, so without this an old failure could overwrite
        // the flush's "Saved".)
        guard generation == saveGeneration else { return }
        if let failure {
            saveStatus = "Could not save. See the notice."
            if !ioFailed { notice = "Could not save: \(failure.localizedDescription)"; ioFailed = true }
            return
        }
        guard saveJob == nil else { return }
        ioFailed = false
        saveStatus = "Saved on this Mac"
    }
    /// True when something on screen shows seconds: a running timer or playing media in the open notch, or
    /// a break session. Otherwise the published clock only moves when the minute changes (clocks, "in 5 min"
    /// and day progress read minutes), so SwiftUI doesn't re-render the whole open notch every second.
    /// A running timer doesn't count while collapsed: the collapsed countdown ticks in its own TimelineView and
    /// the menu bar listens to `secondTick`.
    private var secondsVisible: Bool {
        healthSessionStart != nil || (isExpanded && (state.focus.deadline != nil || (selected == .media && media.playing)))
    }
    /// Fires once a second while a timer runs (for the menu-bar countdown).
    let secondTick = PassthroughSubject<Date, Never>()
    private func tick() {
        let current = Date()
        if secondsVisible || current < now || !Calendar.current.isDate(current, equalTo: now, toGranularity: .minute) { now = current }
        if state.focus.deadline != nil { secondTick.send(current) }
        let now = current
        guard !isSleeping else { return }
        let day = Day.key(now)
        if state.health.day != day {
            var history = state.healthHistory ?? []
            HealthHistory.archive(state.health, into: &history)
            state.healthHistory = history
            state.health = HealthDay(day: day)
        }
        if state.usageDay != day { usageLedger.discard(); state.usage = []; state.usageDay = day }
        if let start = healthSessionStart, now.timeIntervalSince(start) >= 60 {
            if healthSessionMindful { state.health.mindfulSeconds += 60 }
            else { state.health.breaks += 1; state.health.lastBreak = now }
            healthSessionStart = nil; tell("A good moment for yourself. Session complete.")
        }
        if let deadline = state.focus.deadline, deadline <= now, state.focus.finishIfDue(at: now) {
            tell(loc("Timer done · %@", loc(state.focus.phase == .work ? "Ready to focus" : "Time for a break")))
            let sound = state.preferences.timerSound ?? "Glass"
            if sound != "None" { NSSound(named: NSSound.Name(sound))?.play() }
            if state.preferences.revealTimerCompletion ?? false { setExpanded?(true) }
            else { showPeek(.timer, "Timer done", state.focus.phase == .work ? "Ready to focus" : "Time for a break", symbol: "timer", tint: .systemOrange) }
        }
        sampleCount += 1
        // The System module refreshes every 2 s while visible, including the IORegistry-backed metrics.
        if isExpanded && selected == .system && sampleCount % 2 == 0 { system.refresh(detailed: true) }
        if sampleCount % 5 == 1 {
            let elapsed = min(5, max(0, now.timeIntervalSince(lastSample))); lastSample = now
            snap.rememberFrontmostApp()
            checkEyeBreak(elapsed: elapsed)
            if state.preferences.usageEnabled { recordUsage(elapsed) }
            // Usage reaches the saved state live while Screen Time is on screen, otherwise once a minute.
            if isExpanded && selected == .screenTime { commitUsage() }
            // Battery changes arrive through power-source notifications, so collapsed there is nothing to poll.
            if isExpanded { system.refresh(detailed: selected == .system) }
            Task { await media.update(enabled: state.preferences.mediaEnabled, app: state.preferences.mediaApp) }
        }
        if sampleCount % 5 == 3 { media.expirePaused() }
        if sampleCount % 30 == 7 { peekUpcomingEvent(at: now) }
        if sampleCount % 60 == 31, state.preferences.notificationsEnabled ?? false { notifications.ensureRunning() }
        if sampleCount % 60 == 21, state.preferences.replaceSystemHUD ?? false, !hud.isRunning { hud.sync(enabled: true) }   // Accessibility granted since
        if sampleCount % 60 == 11, state.preferences.checkForUpdates ?? false, UpdateCheck.due(last: state.preferences.lastUpdateCheck) { checkForUpdate() }
        if sampleCount % 60 == 1 {
            commitUsage()
            calendar.refreshIfNeeded(now: now)
            applyScheduledProfile()
            // Empty the task and note Trash of anything older than 30 days: on the first tick after launch, then hourly.
            if state.todos.contains(where: { TrashRetention.isExpired(deletedAt: $0.deletedAt, now: now) }) {
                state.todos.removeAll { TrashRetention.isExpired(deletedAt: $0.deletedAt, now: now) }
            }
            if state.notes.contains(where: { TrashRetention.isExpired(deletedAt: $0.deletedAt, now: now) }) {
                state.notes.removeAll { TrashRetention.isExpired(deletedAt: $0.deletedAt, now: now) }
            }
        }
    }
    /// Eye-break reminder (Settings > Health): counts active minutes and shows the overlay when one is due.
    func checkEyeBreak(elapsed: Double) {
        let minutes = state.preferences.eyeBreakMinutes ?? 0
        guard minutes > 0 else { eyeClock = EyeBreakClock(interval: 0); return }
        if eyeClock.interval != Double(minutes * 60) { eyeClock = EyeBreakClock(interval: Double(minutes * 60)) }
        guard !eyeOverlay.isShowing, let anyInput = CGEventType(rawValue: UInt32.max) else { return }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        if eyeClock.advance(elapsed: elapsed, idle: idle) { showEyeBreak() }
    }
    func showEyeBreak() {
        guard !eyeOverlay.isShowing else { return }
        eyeOverlay.onFinish = { [weak self] completed in
            guard let self, completed else { return }
            self.state.health.breaks += 1; self.state.health.lastBreak = Date()
        }
        eyeOverlay.show(seconds: state.preferences.eyeBreakSeconds ?? 20, reduceMotion: state.preferences.reducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, hiddenFromCapture: state.preferences.hideFromCapture == true)
    }
    private func recordUsage(_ elapsed: Double) {
        guard let anyInput = CGEventType(rawValue: UInt32.max),
              CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput) < 120,
              let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier,
              id != Bundle.main.bundleIdentifier else { previousApp = nil; return }
        usageLedger.record(bundleID: id, name: app.localizedName ?? id, elapsed: elapsed, switched: previousApp != id)
        previousApp = id
    }
    /// Moves recorded usage into the saved state. Recording straight into `state` every 5 s re-rendered the
    /// whole notch and rewrote state.json each time, even with Screen Time closed.
    func commitUsage() {
        guard !usageLedger.isEmpty else { return }
        var usage = state.usage
        usageLedger.merge(into: &usage)
        state.usage = usage
    }
    func applyProfile(_ profile: Profile) {
        state.preferences.modules = StatePolicy.modules(profile.modules)
        if !enabled.contains(selected) { selected = enabled[0] }
        if !enabled.contains(state.preferences.defaultModule) { state.preferences.defaultModule = enabled[0] }
        profileName = profile.displayName; activeProfileID = profile.id
    }
    private func applyScheduledProfile() {
        guard state.preferences.scheduledProfiles else { return }
        let hour = Calendar.current.component(.hour, from: now)
        guard let match = StatePolicy.scheduledProfile(state.preferences.profiles, hour: hour) else { return }
        if match.id != lastScheduledProfile { applyProfile(match); lastScheduledProfile = match.id }
    }
    func addTodo(_ text: String, due: Date? = nil) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        state.todos.insert(Todo(title: text, due: due), at: 0)
    }
    /// Loads weather for the saved place when it is stale (15 min), the unit changed, or `force` is set.
    func refreshWeather(force: Bool = false) {
        guard !isPreview, let place = state.preferences.weatherPlace else { return }
        let unit = state.preferences.fahrenheit
        guard force || weather.updatedAt == nil || Date().timeIntervalSince(weather.updatedAt ?? .distantPast) > 900 || weather.displayedFahrenheit != unit else { return }
        Task {
            // Following the Mac: a fresh fix at most every 30 minutes; if it fails, keep the last place.
            var target = place
            if state.preferences.weatherFollowsLocation ?? false, let here = await location.currentPlace() {
                target = here
                if state.preferences.weatherPlace != here { state.preferences.weatherPlace = here }
            }
            await weather.load(target, fahrenheit: unit)
        }
    }
    /// "Use my location" in Weather: asks for Location access the first time.
    func useCurrentLocation() {
        Task {
            guard let here = await location.currentPlace() else {
                weather.error = location.denied ? "Location access is off. Turn it on in System Settings › Privacy & Security › Location Services."
                                                : "Couldn't find your location. Try again, or search for a city."
                return
            }
            state.preferences.weatherFollowsLocation = true
            state.preferences.weatherPlace = here
            await weather.load(here, fahrenheit: state.preferences.fahrenheit)
        }
    }
    /// Event sources that need a running main run loop (IOBluetooth deadlocks if registered during
    /// app init). Called from applicationDidFinishLaunching.
    private func syncMediaFilter() {
        let prefs = state.preferences
        let filter = MediaFilter(hiddenApps: Set(prefs.mediaHiddenApps ?? []), hideWhenPaused: prefs.mediaHideWhenPaused ?? false)
        if media.filter != filter { media.filter = filter }
    }
    func startWatchers() {
        guard persistent else { return }
        hud.sync(enabled: state.preferences.replaceSystemHUD ?? false)
        wireNotifications()
        trackEditors()
        syncMediaFilter()
        media.onSourcePlaying = { [weak self] bundleID in
            guard let self, !(self.state.preferences.mediaSeenApps ?? []).contains(bundleID) else { return }
            self.state.preferences.mediaSeenApps = MediaFilter.remember(bundleID, in: self.state.preferences.mediaSeenApps ?? [])
        }
        system.startPowerWatch()
        devices.startWatching()
        watchForPeeks()
    }
    func shiftCalendar(days: Int) {
        calendarDay = Calendar.current.date(byAdding: .day, value: days, to: calendarDay) ?? calendarDay
    }
    func requestTaskField() {
        if taskSource == 2 { taskSource = 0 }
        taskFieldRequest += 1
    }
    func createNote() {
        let note = Note(); state.notes.insert(note, at: 0)
        selectedNoteID = note.id; select(.notes)
    }
    func addFiles(_ urls: [URL]) {
        for url in urls where url.isFileURL {
            do {
                let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
                if state.shelf.contains(where: { resolve($0)?.standardizedFileURL == url.standardizedFileURL }) { continue }
                state.shelf.append(ShelfItem(bookmark: bookmark, name: url.lastPathComponent))
            } catch { tell("Could not keep \(url.lastPathComponent): \(error.localizedDescription)") }
        }
        select(.shelf)
    }
    func resolve(_ item: ShelfItem) -> URL? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: item.bookmark, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &stale),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
    func chooseFiles() {
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = true; panel.canChooseDirectories = true
        if panel.runModal() == .OK { addFiles(panel.urls) }
    }
    func chooseLauncher(slot: Int) {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications"); panel.prompt = "Choose app"
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        state.preferences.setLauncher(LauncherItem(kind: .app, value: id), at: slot)
    }
    func exportBackup() {
        let panel = NSSavePanel(); panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "OpenNotch-backup-\(Day.key(Date())).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard url.resolvingSymlinksInPath().standardizedFileURL != stateURL.resolvingSymlinksInPath().standardizedFileURL else {
            tell("Choose a different location for your backup."); return
        }
        commitUsage()
        do {
            try writeState(to: url)
            tell("Backup exported. API keys and native Calendar/Reminders are not included.")
        } catch { tell("Could not export backup: \(error.localizedDescription)") }
    }
    func toggleAwake() {
        if let process = keepAwake { if process.isRunning { process.terminate() }; keepAwake = nil; awakeEnabled = false; tell("Normal sleep restored"); return }
        do {
            let process = Process(); process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
            process.arguments = ["-i", "-w", String(ProcessInfo.processInfo.processIdentifier)]
            process.terminationHandler = { [weak self] process in
                Task { @MainActor in
                    if self?.keepAwake === process { self?.keepAwake = nil; self?.awakeEnabled = false }
                }
            }
            try process.run(); keepAwake = process; awakeEnabled = true; tell("Keeping your Mac awake while OpenNotch is running")
        } catch { tell(error.localizedDescription) }
    }
    var isKeepingAwake: Bool { keepAwake?.isRunning == true }
    func shutdown() { tickTimer?.invalidate(); agents.stop(); media.stopStream(); keepAwake?.terminate(); commitUsage(); flush() }
}

@MainActor final class SaveIndicator: ObservableObject {
    @Published var status = "Saved on this Mac"
}

/// Touched only on Store's save queue.
private final class SavedBytes: @unchecked Sendable { var data: Data? }
