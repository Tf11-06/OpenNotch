import AppKit
import ApplicationServices
import NotchCore

/// Notification banners in the notch. macOS has no API for reading other apps' notifications, so this watches
/// the banners Notification Center draws, through Accessibility (which you grant to OpenNotch), the same way
/// screen readers do. Off by default. It reads only what a banner shows (app, title, text) at the moment it
/// appears, keeps the last few in memory only, never writes them to disk and sends nothing anywhere.
@MainActor final class NotificationService: ObservableObject {
    @Published private(set) var feed = NotificationFeed()
    @Published private(set) var running = false
    /// Called for a banner that counts (not a repeat, not from a switched-off app).
    var onBanner: ((NotificationBanner) -> Void)?
    var hiddenApps: () -> Set<String> = { [] }
    var onApp: ((String) -> Void)?

    private var observer: AXObserver?
    private var watchedPID: pid_t = 0
    /// The live banner elements, so a click on the peek can press the real banner (open the sending app).
    private var live: [String: AXUIElement] = [:]
    private var latest: NotificationBanner?

    private var centerApp: NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first }

    func sync(enabled: Bool) {
        if enabled { start() } else { stop() }
    }
    /// Re-attaches if Notification Center restarted or Accessibility was granted since.
    func ensureRunning() {
        guard running || AXIsProcessTrusted() else { return }
        if let pid = centerApp?.processIdentifier, pid != watchedPID { stop(); start() }
    }

    private func start() {
        guard observer == nil, AXIsProcessTrusted(), let app = centerApp else { return }
        var created: AXObserver?
        let callback: AXObserverCallback = { _, element, _, refcon in
            guard let refcon else { return }
            let service = Unmanaged<NotificationService>.fromOpaque(refcon).takeUnretainedValue()
            MainActor.assumeIsolated { service.handle(element) }
        }
        guard AXObserverCreate(app.processIdentifier, callback, &created) == .success, let created else { return }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        for name in [kAXCreatedNotification, kAXLayoutChangedNotification] { AXObserverAddNotification(created, root, name as CFString, refcon) }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        observer = created; watchedPID = app.processIdentifier; running = true
    }
    func stop() {
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observer = nil; watchedPID = 0; running = false; live = [:]
    }

    // MARK: Reading a banner

    private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
    private func actionNames(_ element: AXUIElement) -> [String] {
        var names: CFArray?
        return AXUIElementCopyActionNames(element, &names) == .success ? (names as? [String] ?? []) : []
    }
    private func texts(in element: AXUIElement, depth: Int = 0) -> [String] {
        guard depth < 4, let children = attribute(element, kAXChildrenAttribute as String) as? [AXUIElement] else { return [] }
        var out: [String] = []
        for child in children {
            if (attribute(child, kAXRoleAttribute as String) as? String) == kAXStaticTextRole as String,
               let value = attribute(child, kAXValueAttribute as String) as? String { out.append(value) }
            else { out += texts(in: child, depth: depth + 1) }
        }
        return out
    }
    /// macOS labels a banner's group with the subrole AXNotificationCenterBanner (AXNotificationCenterAlert for
    /// alerts that stay), which leaves out the widgets in the same process.
    private func handle(_ element: AXUIElement) {
        guard let subrole = attribute(element, kAXSubroleAttribute as String) as? String,
              subrole == "AXNotificationCenterBanner" || subrole == "AXNotificationCenterAlert",
              let description = attribute(element, kAXDescriptionAttribute as String) as? String, !description.isEmpty,
              let banner = NotificationBanner.parse(description: description, texts: texts(in: element)) else { return }
        guard let added = feed.add(banner, hiddenApps: hiddenApps()) else { return }
        live[added.signature] = element
        if live.count > 8 { live = live.filter { $0.key == added.signature } }
        latest = added
        onApp?(added.app)
        onBanner?(added)
    }

    // MARK: Actions

    /// Presses the banner if it is still on screen, which opens the app it came from.
    @discardableResult func open(_ banner: NotificationBanner) -> Bool {
        if let element = live[banner.signature], AXUIElementPerformAction(element, kAXPressAction as CFString) == .success { return true }
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == banner.app }) { app.activate(); return true }
        return false
    }
    @discardableResult func openLatest() -> Bool { latest.map(open) ?? false }
    func dismiss(_ banner: NotificationBanner) {
        if let element = live[banner.signature], let name = actionNames(element).first(where: { $0.hasPrefix("Name:Close") }) { AXUIElementPerformAction(element, name as CFString) }
        feed.remove(banner.id)
    }
    func clear() { feed.clear(); latest = nil }

    private var icons: [String: NSImage] = [:]
    /// The sending app's icon: from the running app, else from an installed app of that name (cached).
    func icon(for app: String) -> NSImage? {
        if let cached = icons[app] { return cached }
        var image = NSWorkspace.shared.runningApplications.first { $0.localizedName == app }?.icon
        if image == nil {
            for folder in ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities", NSHomeDirectory() + "/Applications"] {
                let path = "\(folder)/\(app).app"
                if FileManager.default.fileExists(atPath: path) { image = NSWorkspace.shared.icon(forFile: path); break }
            }
        }
        if let image { icons[app] = image }
        return image
    }
    func loadPreview(_ items: [NotificationBanner]) { items.reversed().forEach { feed.add($0, hiddenApps: []) } }
}
