import AppKit
import SwiftUI
import Combine
import Carbon
import NotchCore

@main enum OpenNotchApp {
    @MainActor static func main() {
        if CommandLine.arguments.contains(AgentHookConfig.marker) { AgentHookClient.run() }
        if CommandLine.arguments.contains(StatusLineConfig.marker) { StatusLineClient.run() }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
        withExtendedLifetime(delegate) {}
    }
}

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    /// Hovering opens the notch without making this panel key, and glass draws frosted in a window that
    /// isn't key, so the see-through surface only appeared after a click. Draw active without taking focus.
    @objc func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store(inMemory: CommandLine.arguments.contains("--capture-ui"))
    private var controllers: [NotchWindowController] = []
    private var menuItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var subscriptions = Set<AnyCancellable>()
    private var pointerTimer: Timer?
    private var pointerRate = PointerPolling.none
    private var trackingMenus = 0
    private var globalClick: Any?
    private var localKey: Any?
    private var localScroll: Any?
    /// Horizontal travel of the current trackpad gesture, and whether it already switched modules.
    private var swipeTravel = CGSize.zero
    private var swipeFired = false
    private var pointerMonitors: [Any] = []
    private var hotKeys: [EventHotKeyRef] = []
    private var hotKeyHandler: EventHandlerRef?
    private var hidden = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let flag = CommandLine.arguments.firstIndex(of: "--capture-ui") {
            guard CommandLine.arguments.indices.contains(flag + 1) else {
                fputs("Usage: OpenNotch --capture-ui <output-directory>\n", stderr); exit(1)
            }
            Task { @MainActor in
                do {
                    try await NativeGallery.capture(to: URL(fileURLWithPath: CommandLine.arguments[flag + 1]))
                    NSApp.terminate(nil)
                } catch { fputs("UI capture failed: \(error.localizedDescription)\n", stderr); exit(1) }
            }
            return
        }
        MainMenu.install(target: self, settings: #selector(settings), toggleHidden: #selector(toggleHidden), quit: #selector(quit))
        store.setExpanded = { [weak self] in self?.expand($0) }
        // A question opens the notch without the pointer, so it also closes itself unless the pointer is on it.
        store.agents.onQuestionDone = { [weak self] force in
            guard let self, !self.store.pinned else { return }
            if force || !self.controllers.contains(where: { $0.pointerInside }) { self.expand(false) }
        }
        store.showSettings = { [weak self] in self?.settings() }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "OpenNotch")
        let menu = NSMenu()
        let entries: [(String, Selector, String)] = [("Open OpenNotch", #selector(toggle), ""), ("Settings…", #selector(settings), ","), ("Hide / Show Notch", #selector(toggleHidden), ""), ("Quit OpenNotch", #selector(quit), "q")]
        for (title, action, key) in entries { let entry = NSMenuItem(title: loc(title), action: action, keyEquivalent: key); entry.target = self; menu.addItem(entry) }
        item.menu = menu; menuItem = item
        // Mirror the timer and pending approvals in the menu bar (useful on displays without a notch).
        // Only publishes when the text actually changes: once a second while a timer runs, otherwise rarely.
        store.$now.merge(with: store.secondTick).combineLatest(store.agents.$permissions.map(\.count), store.agents.$questions.map(\.count))
            .map { [weak self] now, approvals, questions -> String in
                guard let self else { return "" }
                if approvals == 0 && questions > 0 { return " Question" }
                if approvals > 0 { return approvals == 1 ? " Approve" : " Approve (\(approvals))" }
                let focus = self.store.state.focus
                return focus.deadline != nil || focus.pausedRemaining != nil ? " " + clockText(focus.remaining(at: now)) : ""
            }
            .removeDuplicates()
            .sink { [weak item] title in
                item?.button?.title = title
                item?.button?.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
                item?.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            }.store(in: &subscriptions)
        rebuildPanels()
        store.$state.map { "\($0.preferences.allDisplays)-\($0.preferences.displayNumber ?? -1)-\($0.preferences.notchOffsetX ?? 0)-\($0.preferences.pillWidth ?? 0)-\($0.preferences.touchMode ?? false)" }.removeDuplicates().dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.rebuildPanels() }
        }.store(in: &subscriptions)
        store.$state.map { "\($0.preferences.width)-\($0.shelf.isEmpty)-\($0.preferences.dashboardRows)-\($0.preferences.hideFromCapture ?? false)" }.removeDuplicates().dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshLayout() }
        }.store(in: &subscriptions)
        store.$peek.map { $0?.id }.removeDuplicates().dropFirst().sink { [weak self] _ in
            // Re-track afterwards: a peek can appear under a still pointer, and its settle needs sampling.
            DispatchQueue.main.async { self?.controllers.forEach { $0.updatePeek() }; self?.trackPointer() }
        }.store(in: &subscriptions)
        store.$selected.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.refreshLayout() } }.store(in: &subscriptions)
        store.$mirrorOn.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.refreshLayout() } }.store(in: &subscriptions)
        store.$roomy.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.refreshLayout() } }.store(in: &subscriptions)
        store.$mediaCompact.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.refreshLayout() } }.store(in: &subscriptions)
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        // After the Mac or its displays wake, or a Space or full-screen app changes, re-check where the notch sits.
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(screenWoke), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(menuStarted), name: NSMenu.didBeginTrackingNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(menuEnded), name: NSMenu.didEndTrackingNotification, object: nil)
        globalClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                // A waiting approval keeps its card on screen: the agent is blocked until it's answered.
                guard let self, !self.store.pinned, NSApp.modalWindow == nil, !self.store.agents.needsAttention, !self.store.translator.loading else { return }
                self.expand(false)
            }
        }
        localKey = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, self.controllers.contains(where: { $0.panel === event.window }) else { return event }
                if event.keyCode == 53 { self.expand(false); return nil }
                if event.modifierFlags.contains(.command), let number = Int(event.charactersIgnoringModifiers ?? ""), number > 0, number <= self.store.enabled.count {
                    self.store.select(self.store.enabled[number - 1]); return nil
                }
                return event
            }
        }
        // Two-finger horizontal swipe on the open notch switches modules, once per gesture.
        localScroll = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty,
                      let controller = self.controllers.first(where: { $0.panel === event.window }), controller.expanded else { return event }
                // Modules whose content scrolls sideways keep the gesture, except over the header row.
                let overHeader = event.locationInWindow.y > controller.panel.frame.height - controller.presentation.topInset
                if self.store.scrollsHorizontally && !overHeader { return event }
                // Touch: a one-finger drag is a scroll event, so only the header row switches modules.
                if self.store.state.preferences.touchMode == true && !overHeader { return event }
                if event.phase.contains(.began) { self.swipeTravel = .zero; self.swipeFired = false }
                guard event.phase.contains(.changed) else { return event }
                self.swipeTravel.width += event.scrollingDeltaX; self.swipeTravel.height += event.scrollingDeltaY
                let horizontal = abs(self.swipeTravel.width) > 2 * abs(self.swipeTravel.height)
                if !self.swipeFired && horizontal && abs(self.swipeTravel.width) > 50 {
                    self.swipeFired = true
                    // Content follows the fingers: dragging it left reveals the next module.
                    self.store.selectAdjacent(self.swipeTravel.width < 0 ? 1 : -1)
                }
                return horizontal && abs(self.swipeTravel.width) > 8 ? nil : event
            }
        }
        // Pointer movement wakes us; no polling while the pointer is still or far from the notch.
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: moves, handler: { [weak self] event in
            let dragging = event.type == .leftMouseDragged
            MainActor.assumeIsolated { self?.trackPointer(); if dragging { self?.trackWindowDrag() } }
        }) { pointerMonitors.append(global) }
        if let release = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.endWindowDrag() }
        }) { pointerMonitors.append(release) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: moves, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.trackPointer() }; return event
        }) { pointerMonitors.append(local) }
        trackPointer()
        registerHotKeys()
        store.$state.map(\.preferences.shortcuts).removeDuplicates { $0 == $1 }.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.registerHotKeys() }
        }.store(in: &subscriptions)
        // After the run loop starts: IOBluetooth's coordinator deadlocks if created during launch.
        DispatchQueue.main.async { [weak self] in self?.store.startWatchers() }
        if !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            if Localizer.askFirstRun(store: store) { return }
            store.tell("Welcome · Hover the notch, or press Control-Option-Space")
            expand(true)
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        store.shutdown()
        pointerTimer?.invalidate()
        pointerMonitors.forEach(NSEvent.removeMonitor)
        if let globalClick { NSEvent.removeMonitor(globalClick) }
        if let localKey { NSEvent.removeMonitor(localKey) }
        hotKeys.forEach { UnregisterEventHotKey($0) }
        if let hotKeyHandler { RemoveEventHandler(hotKeyHandler) }
    }
    /// opennotch://open, opennotch://close, opennotch://toggle, opennotch://module/<name>, opennotch://profile/<name>, opennotch://eyebreak, opennotch://settings
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "opennotch" {
            switch url.host ?? "" {
            case "open": expand(true)
            case "close": expand(false)
            case "toggle": toggle()
            case "settings": settings()
            case "eyebreak": store.showEyeBreak()
            case "profile":
                let name = url.pathComponents.dropFirst().first ?? ""
                store.applyProfile(named: name)
            case "module":
                let name = url.pathComponents.dropFirst().first ?? ""
                if let module = Module.allCases.first(where: { $0.rawValue.lowercased() == name.lowercased() }), store.enabled.contains(module) { store.select(module) }
            default: break
            }
        }
    }
    @objc private func screenChanged() { rebuildPanels() }
    @objc private func screenWoke() { refreshLayout() }
    @objc private func menuStarted() { trackingMenus += 1 }
    @objc private func menuEnded() { trackingMenus = max(0, trackingMenus - 1) }
    private func rebuildPanels() {
        controllers.forEach { $0.hide() }; controllers = []
        for screen in NotchScreens.targets(store.state.preferences) {
            let controller = NotchWindowController(screen: screen, store: store)
            controllers.append(controller)
            if !hidden { controller.show() }
        }
        wireControllers()
        store.isExpanded = false
    }
    private func refreshLayout() { controllers.forEach { $0.refreshLayout() } }
    private func trackPointer() {
        guard !hidden, !store.isSleeping else { pointerTimer?.invalidate(); pointerTimer = nil; pointerRate = .none; return }
        let point = NSEvent.mouseLocation
        for controller in controllers {
            if let decision = controller.pointerDecisionIfNeeded(at: point, menuTracking: trackingMenus > 0) {
                if decision { controllers.filter { $0 !== controller }.forEach { $0.setOpen(false) } }
                controller.setOpen(decision)
            }
        }
        let anyOpen = controllers.contains { $0.expanded }
        if store.isExpanded != anyOpen { store.isExpanded = anyOpen }
        updatePolling(at: point)
    }
    // MARK: Drag-to-snap
    private var snapCandidate: (pid: pid_t, origin: CGPoint)?
    private var snapPID: pid_t?
    private var lastSnapQuery: TimeInterval = 0
    /// Called for global drag events. Accessibility is queried only near the top of the screen, at most
    /// every 0.1 s: a window drag is the frontmost window moving while the pointer sits in its title strip.
    private func trackWindowDrag() {
        guard store.state.preferences.snapZonesEnabled ?? true, !hidden else { return }
        let point = NSEvent.mouseLocation
        guard let controller = controller(at: point) else { return }
        let top = controller.screen.frame.maxY, presentation = controller.presentation
        if store.snapDragging {
            if point.y < top - presentation.surfaceHeight - 40 { cancelWindowDrag(); return }
            let hover = point.y >= top - presentation.surfaceHeight
                ? SnapZoneHit.index(pointerX: point.x, panelMinX: controller.centerX - presentation.width / 2, panelWidth: presentation.width, count: store.snapZones.count)
                : nil
            if store.snapHover != hover { store.snapHover = hover }
            return
        }
        guard point.y >= top - (store.state.preferences.snapHintHeight ?? 24) else { snapCandidate = nil; return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastSnapQuery >= 0.1 else { return }
        lastSnapQuery = now
        guard let window = store.snap.frontmostWindowFrame(),
              point.x >= window.frame.minX, point.x <= window.frame.maxX, point.y >= window.frame.maxY - 44 else { snapCandidate = nil; return }
        if let candidate = snapCandidate, candidate.pid == window.pid {
            guard candidate.origin != window.frame.origin else { return }
            snapPID = window.pid; snapCandidate = nil
            store.snapHover = nil; store.snapDragging = true
            expand(true)
        } else {
            snapCandidate = (window.pid, window.frame.origin)
        }
    }
    /// The display under a point. Includes the top edge row: the pointer can sit exactly at maxY when pushed
    /// against the top, where NSRect.contains (half-open) would find no screen.
    /// Keeps Store.isExpanded and pointer polling in step when an open finishes a run-loop turn later.
    private func wireControllers() {
        for controller in controllers where controller.onOpenChanged == nil {
            controller.onOpenChanged = { [weak self] in
                guard let self else { return }
                let expanded = self.controllers.contains { $0.expanded }
                if self.store.isExpanded != expanded { self.store.isExpanded = expanded }
                self.updatePolling(at: NSEvent.mouseLocation)
            }
        }
    }
    private func controller(at point: NSPoint) -> NotchWindowController? {
        controllers.first { $0.screen.frame.contains(point) } ?? controllers.first { $0.screen.frame.insetBy(dx: 0, dy: -1).contains(point) }
    }
    private func endWindowDrag() {
        snapCandidate = nil
        guard store.snapDragging else { return }
        if let hover = store.snapHover, store.snapZones.indices.contains(hover), let pid = snapPID {
            let layout = store.snapZones[hover]
            let screen = controllers.first(where: { $0.expanded })?.screen
            // Let the window server finish the drag before resizing the window.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                guard let self else { return }
                do { try self.store.snap.apply(layout, pid: pid, screen: screen) } catch { self.store.tell(error.localizedDescription) }
            }
        }
        cancelWindowDrag()
    }
    private func cancelWindowDrag() {
        store.snapDragging = false; store.snapHover = nil; snapPID = nil
        expand(false)
    }
    /// Hover-intent delays need samples while the pointer is stationary: 30 Hz only while a delay is
    /// counting down, 4 Hz while the pointer is away from an open notch. Otherwise mouse moves alone drive tracking.
    private func updatePolling(at point: NSPoint) {
        let rate = hidden ? .none : controllers.map { $0.pollingRate(at: point) }.max() ?? .none
        guard rate != pointerRate else { return }
        pointerTimer?.invalidate(); pointerTimer = nil; pointerRate = rate
        guard rate != .none else { return }
        let interval = rate == .fast ? 1.0 / 30.0 : 0.25
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.trackPointer() }
        }
        timer.tolerance = rate == .fast ? 0.005 : 0.05
        RunLoop.main.add(timer, forMode: .common)
        pointerTimer = timer
    }
    func expand(_ value: Bool, keyboardFocus: Bool = false) {
        guard !hidden else { return }
        if value {
            let target = controllers.first(where: { $0.expanded }) ?? controller(at: NSEvent.mouseLocation) ?? controllers.first
            target?.refreshLayout()
            target?.setOpen(true, explicit: true, keyboardFocus: keyboardFocus)
        } else {
            controllers.forEach { $0.setOpen(false, explicit: true) }
        }
        store.isExpanded = controllers.contains { $0.expanded }
        updatePolling(at: NSEvent.mouseLocation)
    }
    @objc private func toggle() {
        if hidden { hidden = false; store.notchHidden = false; controllers.forEach { $0.show() } }
        expand(!store.isExpanded, keyboardFocus: true)
    }
    @objc private func toggleHidden() {
        hidden.toggle(); store.notchHidden = hidden
        controllers.forEach { if hidden { $0.hide() } else { $0.show() } }
        store.isExpanded = false
    }
    @objc private func quit() { NSApplication.shared.terminate(nil) }
    @objc func settings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 700), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            window.title = "OpenNotch Settings"; window.isReleasedWhenClosed = false
            window.titlebarAppearsTransparent = true; window.titleVisibility = .hidden; window.appearance = NSAppearance(named: .darkAqua)
            window.isOpaque = false; window.backgroundColor = .clear
            window.contentView = NSHostingView(rootView: SettingsView(store: store))
            window.center(); settingsWindow = window
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
    /// Registers every action's shortcut (none conflict, and the recorder refuses combinations macOS reserves).
    /// Runs at launch and whenever Settings changes a shortcut; actions macOS refuses are listed in Settings.
    private func registerHotKeys() {
        if hotKeyHandler == nil {
            let pointer = Unmanaged.passUnretained(self).toOpaque()
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, data in
                guard let data, let event else { return noErr }
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                let delegate = Unmanaged<AppDelegate>.fromOpaque(data).takeUnretainedValue()
                Task { @MainActor in delegate.runShortcut(index: Int(id.id) - 1) }
                return noErr
            }, 1, &spec, pointer, &hotKeyHandler)
        }
        hotKeys.forEach { UnregisterEventHotKey($0) }; hotKeys = []
        var refused = Set<ShortcutAction>()
        let map = ShortcutMap.resolve(store.state.preferences.shortcuts)
        for (index, action) in ShortcutAction.allCases.enumerated() {
            guard let shortcut = map[action], let code = shortcut.keyCode, shortcut.isUsable else { continue }
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(code, shortcut.modifiers, EventHotKeyID(signature: 0x4F4E5443, id: UInt32(index + 1)), GetApplicationEventTarget(), 0, &reference)
            if status == noErr, let reference { hotKeys.append(reference) } else { refused.insert(action) }
        }
        if store.shortcutIssues != refused { store.shortcutIssues = refused }
        if refused.contains(.toggle) { store.tell(loc("%@ is in use. Open the notch from the menu bar.", map[.toggle]?.display ?? loc("That shortcut"))) }
    }
    func runShortcut(index: Int) {
        guard !store.recordingShortcut, ShortcutAction.allCases.indices.contains(index) else { return }
        switch ShortcutAction.allCases[index] {
        case .toggle: toggle()
        case .nextModule, .previousModule:
            guard !hidden else { return }
            if !store.isExpanded { expand(true) }
            store.selectAdjacent(ShortcutAction.allCases[index] == .nextModule ? 1 : -1)
        case .pin:
            guard !hidden else { return }
            store.pinned.toggle()
            if store.pinned && !store.isExpanded { expand(true) }
            store.tell(store.pinned ? "Pinned open" : "Unpinned")
        case .snooze:
            store.toggleSnooze()
        }
    }
}
