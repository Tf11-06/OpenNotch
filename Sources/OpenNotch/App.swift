import AppKit
import SwiftUI
import Combine
import Carbon
import NotchCore

@main enum OpenNotchApp {
    @MainActor static func main() {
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
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store(inMemory: CommandLine.arguments.contains("--capture-ui"))
    private var controllers: [NotchWindowController] = []
    private var menuItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var subscriptions = Set<AnyCancellable>()
    private var pointerTimer: Timer?
    private var trackingMenus = 0
    private var globalClick: Any?
    private var localKey: Any?
    private var hotKey: EventHotKeyRef?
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
        store.setExpanded = { [weak self] in self?.expand($0) }
        store.showSettings = { [weak self] in self?.settings() }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "OpenNotch")
        let menu = NSMenu()
        let entries: [(String, Selector, String)] = [("Open OpenNotch", #selector(toggle), ""), ("Settings…", #selector(settings), ","), ("Hide / Show Notch", #selector(toggleHidden), ""), ("Quit OpenNotch", #selector(quit), "q")]
        for (title, action, key) in entries { let entry = NSMenuItem(title: title, action: action, keyEquivalent: key); entry.target = self; menu.addItem(entry) }
        item.menu = menu; menuItem = item
        rebuildPanels()
        store.$state.map { $0.preferences.allDisplays }.removeDuplicates().dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.rebuildPanels() }
        }.store(in: &subscriptions)
        store.$state.map { "\($0.preferences.width)-\($0.shelf.isEmpty)" }.removeDuplicates().dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshLayout() }
        }.store(in: &subscriptions)
        store.$selected.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.refreshLayout() } }.store(in: &subscriptions)
        store.$roomy.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.refreshLayout() } }.store(in: &subscriptions)
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(menuStarted), name: NSMenu.didBeginTrackingNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(menuEnded), name: NSMenu.didEndTrackingNotification, object: nil)
        globalClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.store.pinned, NSApp.modalWindow == nil else { return }; self.expand(false)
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
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.trackPointer() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pointerTimer = timer
        registerHotKey()
        if !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            store.tell("Welcome · Hover the notch, or press Control–Option–Space")
            expand(true)
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        store.shutdown()
        pointerTimer?.invalidate()
        if let globalClick { NSEvent.removeMonitor(globalClick) }
        if let localKey { NSEvent.removeMonitor(localKey) }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let hotKeyHandler { RemoveEventHandler(hotKeyHandler) }
    }
    @objc private func screenChanged() { rebuildPanels() }
    @objc private func menuStarted() { trackingMenus += 1 }
    @objc private func menuEnded() { trackingMenus = max(0, trackingMenus - 1) }
    private func rebuildPanels() {
        controllers.forEach { $0.hide() }; controllers = []
        let screens = store.state.preferences.allDisplays ? NSScreen.screens : [NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main].compactMap { $0 }
        for screen in screens {
            let controller = NotchWindowController(screen: screen, store: store)
            controllers.append(controller)
            if !hidden { controller.show() }
        }
        store.isExpanded = false
    }
    private func refreshLayout() { controllers.forEach { $0.refreshLayout() } }
    private func trackPointer() {
        guard !hidden, !store.isSleeping else { return }
        let point = NSEvent.mouseLocation
        for controller in controllers {
            if let decision = controller.pointerDecision(at: point, menuTracking: trackingMenus > 0) {
                if decision { controllers.filter { $0 !== controller }.forEach { $0.setOpen(false) } }
                controller.setOpen(decision)
            }
        }
        let anyOpen = controllers.contains { $0.expanded }
        if store.isExpanded != anyOpen { store.isExpanded = anyOpen }
    }
    func expand(_ value: Bool, keyboardFocus: Bool = false) {
        guard !hidden else { return }
        if value {
            let target = controllers.first(where: { $0.expanded }) ?? controllers.first(where: { $0.screen.frame.contains(NSEvent.mouseLocation) }) ?? controllers.first
            target?.refreshLayout()
            target?.setOpen(true, explicit: true, keyboardFocus: keyboardFocus)
        } else {
            controllers.forEach { $0.setOpen(false, explicit: true) }
        }
        store.isExpanded = controllers.contains { $0.expanded }
    }
    @objc private func toggle() {
        if hidden { hidden = false; controllers.forEach { $0.show() } }
        expand(!store.isExpanded, keyboardFocus: true)
    }
    @objc private func toggleHidden() {
        hidden.toggle()
        controllers.forEach { if hidden { $0.hide() } else { $0.show() } }
        store.isExpanded = false
    }
    @objc private func quit() { NSApplication.shared.terminate(nil) }
    @objc func settings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 650, height: 640), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.title = "OpenNotch Settings"; window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(store: store))
            window.center(); settingsWindow = window
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
    private func registerHotKey() {
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, data in
            guard let data else { return noErr }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(data).takeUnretainedValue()
            Task { @MainActor in delegate.toggle() }
            return noErr
        }, 1, &spec, pointer, &hotKeyHandler)
        let id = EventHotKeyID(signature: 0x4F4E5443, id: 1)
        let status = RegisterEventHotKey(UInt32(kVK_Space), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr { store.tell("Control–Option–Space is in use. Open the notch from the menu bar.") }
    }
}
