import AppKit
import Combine
import NotchCore
import UserNotifications
import UniformTypeIdentifiers

@MainActor final class Store: ObservableObject {
    @Published var state: SavedState { didSet { scheduleSave() } }
    @Published var selected: Module = .dashboard
    @Published var now = Date()
    @Published var notice: String?
    @Published var pinned = false
    @Published var roomy = false
    @Published var selectedNoteID: UUID?
    @Published var taskDraft = ""
    @Published var taskSource = 0
    @Published var taskQuery = ""
    @Published var reminderListID = ""
    @Published var reminderHasDueDate = false
    @Published var reminderDueDate = Date()
    @Published var shelfBusy = false
    @Published var translationDraft = ""
    @Published var translationLanguage = "Spanish"
    @Published var translationCloud = false
    @Published var translationCloudModel = "gpt-4.1-mini"
    @Published private(set) var awakeEnabled = false
    @Published private(set) var saveStatus = "Saved on this Mac"
    @Published var isExpanded = false
    @Published var isSleeping = false
    @Published var profileName = "Custom"
    @Published var activeProfileID: UUID?
    @Published var healthSessionStart: Date?
    @Published var healthSessionMindful = true
    var showSettings: (() -> Void)?
    var setExpanded: ((Bool) -> Void)?
    let calendar: CalendarService
    let media = MediaService()
    let system = SystemService()
    let weather = WeatherService()
    let devices = BluetoothService()
    let code = CodeService()
    let translator = TranslationService()
    let snap = SnapService()
    private let stateURL: URL
    private let persistent: Bool
    private var saveJob: DispatchWorkItem?
    private var tickTimer: Timer?
    private var sampleCount = 0
    private var lastSample = Date()
    private var previousApp: String?
    private var lastScheduledProfile: UUID?
    private var keepAwake: Process?
    private var noticeGeneration = UUID()
    private var ioFailed = false
    private var storageWritable = true
    var isPreview: Bool { !persistent }

    init(inMemory: Bool = false) {
        persistent = !inMemory
        calendar = CalendarService(loadOnInit: !inMemory)
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("OpenNotch", isDirectory: true)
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
        selected = initial.preferences.modules.contains(initial.preferences.defaultModule) ? initial.preferences.defaultModule : .dashboard
        notice = loadError
        if !storageWritable { saveStatus = "Saving paused — storage recovery failed" }
        tickTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.isSleeping = true; self?.flush() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.isSleeping = false; self?.lastSample = Date(); self?.tick() }
        }
        tick()
    }
    var enabled: [Module] { state.preferences.modules.isEmpty ? [.dashboard] : state.preferences.modules }
    func select(_ module: Module) { selected = module; setExpanded?(true) }
    func tell(_ message: String) {
        notice = message
        let generation = UUID(); noticeGeneration = generation
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            if self?.noticeGeneration == generation { self?.notice = nil }
        }
    }
    private func scheduleSave() {
        guard persistent, storageWritable else { return }
        saveJob?.cancel()
        saveStatus = "Saving…"
        let job = DispatchWorkItem { [weak self] in self?.flush() }
        saveJob = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: job)
    }
    func flush() {
        guard persistent, storageWritable else { return }
        saveJob?.cancel()
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(state).write(to: stateURL, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: stateURL.path)
            ioFailed = false
            saveStatus = "Saved on this Mac"
        } catch {
            saveStatus = "Could not save — see notice"
            if !ioFailed { notice = "Could not save: \(error.localizedDescription)"; ioFailed = true }
        }
    }
    private func tick() {
        now = Date()
        guard !isSleeping else { return }
        let day = Day.key(now)
        if state.health.day != day { state.health = HealthDay(day: day) }
        if state.usageDay != day { state.usage = []; state.usageDay = day }
        if let start = healthSessionStart, now.timeIntervalSince(start) >= 60 {
            if healthSessionMindful { state.health.mindfulSeconds += 60 }
            else { state.health.breaks += 1; state.health.lastBreak = now }
            healthSessionStart = nil; tell("A good moment for yourself. Session complete.")
        }
        if let deadline = state.focus.deadline, deadline <= now, state.focus.finishIfDue(at: now) {
            tell("Timer done · \(state.focus.phase == .work ? "Ready to focus" : "Time for a break")")
            let sound = state.preferences.timerSound ?? "Glass"
            if sound != "None" { NSSound(named: NSSound.Name(sound))?.play() }
            if state.preferences.revealTimerCompletion ?? true { setExpanded?(true) }
        }
        sampleCount += 1
        if sampleCount % 5 == 1 {
            let elapsed = min(5, max(0, now.timeIntervalSince(lastSample))); lastSample = now
            snap.rememberFrontmostApp()
            if state.preferences.usageEnabled { recordUsage(elapsed) }
            if isExpanded || sampleCount % 30 == 1 { system.refresh() }
            if state.preferences.mediaEnabled { Task { await media.refresh(app: state.preferences.mediaApp) } }
        }
        if sampleCount % 60 == 1 {
            calendar.refresh()
            applyScheduledProfile()
            let cutoff = now.addingTimeInterval(-30 * 86400)
            if state.todos.contains(where: { ($0.deletedAt ?? .distantFuture) < cutoff }) {
                state.todos.removeAll { ($0.deletedAt ?? .distantFuture) < cutoff }
            }
            if state.notes.contains(where: { ($0.deletedAt ?? .distantFuture) < cutoff }) {
                state.notes.removeAll { ($0.deletedAt ?? .distantFuture) < cutoff }
            }
        }
    }
    private func recordUsage(_ elapsed: Double) {
        guard let anyInput = CGEventType(rawValue: UInt32.max),
              CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput) < 120,
              let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier,
              id != Bundle.main.bundleIdentifier else { previousApp = nil; return }
        if let index = state.usage.firstIndex(where: { $0.bundleID == id }) {
            state.usage[index].seconds += elapsed
            if previousApp != id { state.usage[index].switches += 1 }
        } else { state.usage.append(UsageEntry(bundleID: id, name: app.localizedName ?? id, seconds: elapsed, switches: 1)) }
        previousApp = id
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
    func addTodo(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        state.todos.insert(Todo(title: text), at: 0)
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
        var apps = state.preferences.launchers
        guard apps.indices.contains(slot) else { return }
        apps[slot] = id; state.preferences.launcherBundleIDs = apps
    }
    func exportBackup() {
        let panel = NSSavePanel(); panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "OpenNotch-backup-\(Day.key(Date())).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard url.resolvingSymlinksInPath().standardizedFileURL != stateURL.resolvingSymlinksInPath().standardizedFileURL else {
            tell("Choose a different location for your backup."); return
        }
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(state).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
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
    func shutdown() { tickTimer?.invalidate(); keepAwake?.terminate(); flush() }
}
