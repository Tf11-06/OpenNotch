import SwiftUI
import ServiceManagement
import AppKit
import NotchCore

/// Sidebar Settings: App and Notch pages, one page per module, and About.
enum SettingsPageID: Hashable {
    case general, interaction, shortcuts, privacy, layout, activities, dropActions, snapZones, module(Module), about
    var title: String { loc(englishTitle) }
    var englishTitle: String {
        switch self {
        case .general: return "General"
        case .interaction: return "Interaction"
        case .shortcuts: return "Keyboard Shortcuts"
        case .privacy: return "Privacy"
        case .layout: return "Layout"
        case .activities: return "Live Activities"
        case .dropActions: return "Drop Actions"
        case .snapZones: return "Snap Zones"
        case .module(let module): return module.title
        case .about: return "About"
        }
    }
    /// The System Settings-style icon color for each page.
    var tint: Color {
        switch self {
        case .general: return Color(white: 0.5)
        case .interaction: return .blue
        case .shortcuts: return Color(white: 0.5)
        case .privacy: return .blue
        case .layout: return .indigo
        case .activities: return .orange
        case .dropActions: return .green
        case .snapZones: return .teal
        case .about: return Color(white: 0.5)
        case .module(let module):
            switch module {
            case .dashboard: return .indigo
            case .media: return .pink
            case .calendar: return .red
            case .todo: return .orange
            case .notes: return .yellow
            case .pomodoro: return .red
            case .dayProgress: return .orange
            case .screenTime: return .purple
            case .health: return .green
            case .weather: return .blue
            case .shelf: return .teal
            case .snap: return .teal
            case .bluetooth: return .blue
            case .system: return Color(white: 0.5)
            case .translation: return .blue
            case .code: return .indigo
            case .agents: return .purple
            case .notifications: return .red
            }
        }
    }
    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .interaction: return "hand.point.up.left"
        case .shortcuts: return "keyboard"
        case .privacy: return "hand.raised"
        case .layout: return "rectangle.split.2x1"
        case .activities: return "bolt"
        case .dropActions: return "square.and.arrow.down.on.square"
        case .snapZones: return "rectangle.split.3x1"
        case .module(let module): return module.symbol
        case .about: return "info.circle"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: Store
    @State private var page: SettingsPageID
    @State private var query = ""
    @State private var loginEnabled = SMAppService.mainApp.status == .enabled
    @State private var codeCredentialDrafts: [String: String] = [:]
    @State private var status = ""
    /// `initialTab` picks a page for the capture gallery.
    init(store: Store, initialTab: Int = 0) {
        self.store = store
        let pages: [SettingsPageID] = [.interaction, .module(.dashboard), .layout, .module(.media), .about, .general, .module(.agents), .shortcuts, .snapZones, .module(.health), .module(.code), .module(.notifications), .activities, .module(.notes), .module(.todo)]
        _page = State(initialValue: pages[min(max(0, initialTab), pages.count - 1)])
    }
    private let appPages: [SettingsPageID] = [.general, .interaction, .shortcuts, .privacy]
    private let notchPages: [SettingsPageID] = [.layout, .activities, .dropActions, .snapZones]
    private func matches(_ page: SettingsPageID) -> Bool { query.isEmpty || page.title.localizedCaseInsensitiveContains(query) }

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 236).background(SidebarMaterial())
            Divider().opacity(0.35)
            ZStack(alignment: .bottom) {
                content.id(page).transition(.opacity)
                if !status.isEmpty {
                    Text(status).font(.system(size: 11)).padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule()).padding(.bottom, 12)
                        .onTapGesture { status = "" }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background {
                    ZStack {
                        Color(white: 0.105)
                        RadialGradient(colors: [Theme.accent.opacity(0.13), .clear], center: .topLeading, startRadius: 0, endRadius: 520)
                        RadialGradient(colors: [Color.indigo.opacity(0.07), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 480)
                    }
                }
                .animation(.smooth(duration: 0.18), value: page)
        }
        .id("\(store.state.preferences.accent ?? "")\(store.state.preferences.accentCustom ?? "")") // rebuild so every control picks up a new accent
        .frame(minWidth: 860, minHeight: 600)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }

    // MARK: Sidebar
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search", text: $query).textFieldStyle(.plain)
            }.font(.system(size: 13)).padding(.horizontal, 9).padding(.vertical, 6)
                .background(.white.opacity(0.08), in: Capsule()).overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 0.5))
                .padding(.top, 44) // clears the window buttons
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    group("App", "macwindow", appPages)
                    group("Notch", "rectangle.topthird.inset.filled", notchPages)
                    group("Modules", "square.grid.2x2", Module.allCases.map { .module($0) })
                    group("Info", "info.circle", [.about])
                }
            }
        }.padding(.horizontal, 12).padding(.bottom, 12)
    }
    @ViewBuilder private func group(_ title: String, _ symbol: String, _ pages: [SettingsPageID]) -> some View {
        let visible = pages.filter(matches)
        if !visible.isEmpty {
            Text(loc(title)).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                .padding(.top, 12).padding(.bottom, 3).padding(.leading, 8)
            ForEach(visible, id: \.self) { item in
                let selected = page == item
                Button { page = item } label: {
                    HStack(spacing: 9) {
                        SettingsIcon(symbol: item.symbol, tint: item.tint, size: 21)
                        Text(item.title).font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
                        Spacer()
                        if case .module(let module) = item, !store.enabled.contains(module) {
                            Text("Off").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                        }
                    }.padding(.horizontal, 7).padding(.vertical, 3)
                        .background(selected ? AnyShapeStyle(Theme.accent.opacity(0.24)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(selected ? Theme.accent.opacity(0.55) : .clear, lineWidth: 0.7))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }

    // MARK: Pages
    @ViewBuilder private var content: some View {
        switch page {
        case .general: general
        case .interaction: interaction
        case .shortcuts: shortcuts
        case .privacy: privacy
        case .layout: layout
        case .activities: activities
        case .dropActions: dropActions
        case .snapZones: snapZones
        case .module(let module): modulePage(module)
        case .about: about
        }
    }
    private var prefs: Binding<Preferences> { $store.state.preferences }
    private func optional<T>(_ key: WritableKeyPath<Preferences, T?>, _ fallback: T) -> Binding<T> {
        Binding(get: { store.state.preferences[keyPath: key] ?? fallback }, set: { store.state.preferences[keyPath: key] = $0 })
    }

    private var general: some View {
        SettingsPage(title: "General", subtitle: "Appearance, startup, displays and data") {
            SettingsSection(title: "Appearance") {
                SettingsRow(symbol: "paintpalette", title: "Accent Color", subtitle: "Pick one of five, or use the color wheel for any color", divider: false) {
                    AccentPicker(accent: $store.state.preferences.accent, custom: $store.state.preferences.accentCustom)
                }
            }
            SettingsSection(title: "Startup") {
                SettingsRow(symbol: "power", title: "Launch at Login", subtitle: "Start OpenNotch when you log in") {
                    SettingsSwitch(isOn: $loginEnabled).onChange(of: loginEnabled) { _, enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            if SMAppService.mainApp.status == .requiresApproval { status = "Allow OpenNotch in System Settings, General, Login Items." }
                        } catch { status = error.localizedDescription; loginEnabled = SMAppService.mainApp.status == .enabled }
                    }
                }
                SettingsRow(symbol: "rectangle.stack", title: "Open at Launch", subtitle: "The module shown the first time the notch opens", divider: false) {
                    Picker("", selection: prefs.defaultModule) { ForEach(store.enabled) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 170)
                }
            }
            displaySection
            SettingsSection(title: "Language", footer: "Restart OpenNotch to apply a new language. Missing translations show in English.") {
                SettingsRow(symbol: "globe", title: "Language", divider: store.state.preferences.language != nil && (store.state.preferences.language ?? Localizer.running) != Localizer.running) {
                    Picker("", selection: Binding(get: { store.state.preferences.language ?? "" }, set: { store.state.preferences.language = $0.isEmpty ? nil : $0 })) {
                        Text(loc("Mac language")).tag("")
                        ForEach(AppLanguage.supported, id: \.code) { Text($0.name).tag($0.code) }
                    }.labelsHidden().frame(width: 190)
                }
                if (store.state.preferences.language ?? AppLanguage.system()) != Localizer.running {
                    SettingsRow(symbol: "arrow.clockwise", title: "Restart to Apply", divider: false) { SettingsButton(title: "Restart Now", prominent: true) { store.flush(); Localizer.relaunch() } }
                }
            }
            SettingsSection(title: "Updates", footer: "OpenNotch never checks on its own unless this is on. The check sends nothing but a request for the newest release to GitHub, once a day.") {
                SettingsRow(symbol: "arrow.down.circle", title: "Check for Updates", subtitle: "Ask GitHub once a day for a newer release") { SettingsSwitch(isOn: optional(\.checkForUpdates, false)) }
                SettingsRow(symbol: "arrow.clockwise.circle", title: "Check Now", subtitle: updateStatus, divider: false) {
                    HStack(spacing: 8) {
                        if case .available(let release) = store.updateOutcome { SettingsButton(title: "View Release", prominent: true) { NSWorkspace.shared.open(release.url) } }
                        SettingsButton(title: store.checkingForUpdate ? "Checking…" : "Check Now") { store.checkForUpdate() }.disabled(store.checkingForUpdate)
                    }
                }
            }
            SettingsSection(title: "Motion") {
                SettingsRow(symbol: "figure.walk.motion", title: "Reduce Animation", subtitle: "Open and close instantly and pause decorative motion", divider: false) { SettingsSwitch(isOn: prefs.reducedMotion) }
            }
            SettingsSection(title: "Backup") {
                SettingsRow(symbol: "square.and.arrow.up", title: "Export Backup", subtitle: "Notes, tasks, preferences and file bookmarks. Credentials are never included.") {
                    SettingsButton(title: "Export…") { store.exportBackup() }
                }
                SettingsRow(symbol: "folder", title: "Local Data", subtitle: "Application Support/OpenNotch/state.json", divider: false) {
                    SettingsButton(title: "Show in Finder") {
                        store.flush()
                        NSWorkspace.shared.open(FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("OpenNotch"))
                    }
                }
            }
        }
    }

    private var interaction: some View {
        SettingsPage(title: "Interaction", subtitle: "How the notch opens and closes") {
            SettingsSection(title: "Interaction") {
                SettingsRow(symbol: "cursorarrow.rays", title: "Activation Trigger", subtitle: "How you want to reveal the notch") {
                    PillPicker(selection: prefs.expandOnHover, options: [(true, "Hover"), (false, "Hover + Click")])
                }
                SettingsRow(symbol: "timer", title: "Hover Delay", subtitle: "How long to hover before the notch expands") {
                    hoverDelayControl
                        .disabled(!store.state.preferences.expandOnHover).opacity(store.state.preferences.expandOnHover ? 1 : 0.4)
                }
                SettingsRow(symbol: "cursorarrow.motionlines", title: "Deactivation Trigger", subtitle: "How you want to close the notch") {
                    PillPicker(selection: optional(\.deactivation, .mouseLeave), options: Deactivation.allCases.map { ($0, $0.title) })
                }
                SettingsRow(symbol: "arrow.up.left.and.arrow.down.right", title: "Open Animation", subtitle: "How the notch expands when opening") {
                    PillPicker(selection: optional(\.openAnimation, .standard), options: OpenAnimation.allCases.map { ($0, $0.title) })
                }
                SettingsRow(symbol: "arrow.down.right.and.arrow.up.left", title: "Hide Animation Speed", subtitle: "How quickly the notch collapses when closing", divider: false) {
                    PillPicker(selection: optional(\.hideSpeed, .standard), options: HideSpeed.allCases.map { ($0, $0.title) })
                }
            }
            SettingsSection(title: "Hide Menu Bar") {
                SettingsRow(symbol: "menubar.rectangle", title: "Hide Menu Bar While Expanded", subtitle: "Covers the menu bar while the notch is open so the panel reads as one surface", divider: false) {
                    SettingsSwitch(isOn: optional(\.hideMenuBar, false))
                }
            }
            resetRow { store.state.preferences.expandOnHover = true; store.state.preferences.hoverDelay = nil; store.state.preferences.hoverDelaySeconds = nil; store.state.preferences.deactivation = nil
                store.state.preferences.openAnimation = nil; store.state.preferences.hideSpeed = nil; store.state.preferences.hideMenuBar = nil }
        }
    }

    /// A slider for any delay, with the named presets underneath as shortcuts.
    private var hoverDelayControl: some View {
        let seconds = HoverDelay.resolved(custom: store.state.preferences.hoverDelaySeconds, preset: store.state.preferences.hoverDelay)
        return VStack(alignment: .trailing, spacing: 8) {
            HStack {
                // Rounded to 0.05 here rather than with `step:`, which would draw 20 tick marks.
                Slider(value: Binding(get: { seconds },
                                      set: { store.state.preferences.hoverDelaySeconds = ($0 * 20).rounded() / 20 }), in: HoverDelay.range)
                    .frame(width: 180).accessibilityLabel(loc("Hover Delay")).accessibilityValue(loc("%.2f s", seconds))
                Text(loc("%.2f s", seconds)).font(.system(size: 12)).monospacedDigit().frame(width: 52, alignment: .trailing)
            }
            // nil is the Custom pill: selected once the slider has been used, until a preset is picked.
            PillPicker(selection: Binding(get: { store.state.preferences.hoverDelaySeconds == nil ? store.state.preferences.hoverDelay ?? .standard : nil },
                                          set: {
                                              if let preset = $0 { store.state.preferences.hoverDelay = preset; store.state.preferences.hoverDelaySeconds = nil }
                                              else { store.state.preferences.hoverDelaySeconds = seconds }
                                          }),
                       options: HoverDelay.allCases.map { (Optional($0), $0.title) } + [(nil, "Custom")])
        }
    }

    private func percentSlider(_ symbol: String, _ title: String, _ subtitle: String? = nil, key: WritableKeyPath<Preferences, Double?>, standard: Double,
                               range: ClosedRange<Double>, divider: Bool = true) -> some View {
        SettingsRow(symbol: symbol, title: title, subtitle: subtitle, divider: divider) {
            HStack {
                Slider(value: Binding(get: { store.state.preferences[keyPath: key] ?? standard },
                                      set: { store.state.preferences[keyPath: key] = abs($0 - standard) < 0.005 ? nil : $0 }), in: range, step: 0.05).frame(width: 180)
                Text("\(Int(((store.state.preferences[keyPath: key] ?? standard) * 100).rounded()))%").font(.system(size: 12)).monospacedDigit().frame(width: 52, alignment: .trailing)
            }
        }
    }
    /// Solid or glass, and how the surface tints and fades toward its bottom edge.
    private var appearanceSection: some View {
        let glass = store.state.preferences.surfaceGlass ?? false
        return SettingsSection(title: "Surface", footer: glass ? "Glass shows the desktop through the notch below the camera band. It is a little heavier on the GPU than solid." : "Solid black is the lightest and blends into the camera notch.") {
            SettingsRow(symbol: "circle.lefthalf.filled", title: "Style") {
                PillPicker(selection: Binding(get: { store.state.preferences.surfaceGlass ?? false }, set: { store.state.preferences.surfaceGlass = $0 ? true : nil }), options: [(false, "Solid"), (true, "Glass")])
            }
            if glass {
                percentSlider("drop.halffull", "Glass Depth", "Higher is darker and calmer, lower shows more of the desktop", key: \.glassDepth, standard: SurfaceAppearance.standard.depth, range: SurfaceAppearance.depthRange)
            }
            percentSlider("paintbrush.pointed", "Tint", "Accent color along the bottom edge", key: \.surfaceTint, standard: SurfaceAppearance.standard.tint, range: SurfaceAppearance.tintRange)
            percentSlider("arrow.up.and.down", "Gradient Reach", "How far up the fade travels", key: \.surfaceReach, standard: SurfaceAppearance.standard.reach, range: SurfaceAppearance.reachRange)
            percentSlider("rectangle.bottomthird.inset.filled", "Clear Bottom Edge", "How see-through the bottom of the notch gets", key: \.surfaceClear, standard: SurfaceAppearance.standard.clear, range: SurfaceAppearance.clearRange, divider: false)
        }
    }
    private var updateStatus: String? {
        switch store.updateOutcome {
        case .none: return nil
        case .upToDate(let version)?: return loc("You're up to date (%@)", version)
        case .available(let release)?: return loc("%@ is available", release.name)
        case .noRelease?: return "No release has been published yet"
        case .failed?: return "Couldn't reach GitHub"
        }
    }
    /// Which display hosts the notch, and (for screens without a camera notch) where and how wide it sits.
    @ViewBuilder private var displaySection: some View {
        let targets = NotchScreens.targets(store.state.preferences)
        let notchless = targets.filter { !NotchScreens.hasNotch($0) }
        let room = notchless.map { NotchPlacement.maxOffset(screenWidth: $0.frame.width) }.min() ?? 0
        SettingsSection(title: "Displays", footer: notchless.isEmpty ? "The camera notch is fixed in place, so position and width only apply to displays without one." : "Displays without a camera notch get a pill at the top. Nudge it sideways and set its width.") {
            SettingsRow(symbol: "display.2", title: "Show on All Displays", subtitle: "Add a notch to every connected screen") { SettingsSwitch(isOn: prefs.allDisplays) }
            SettingsRow(symbol: "display", title: "Display", subtitle: "Automatic uses the built-in display", divider: !notchless.isEmpty) {
                Picker("", selection: Binding(get: { store.state.preferences.displayNumber ?? -1 }, set: { store.state.preferences.displayNumber = $0 < 0 ? nil : $0 })) {
                    Text("Automatic").tag(-1)
                    ForEach(NSScreen.screens, id: \.self) { screen in Text(screen.localizedName).tag(NotchScreens.number(screen) ?? -1) }
                }.labelsHidden().frame(width: 190).disabled(store.state.preferences.allDisplays)
            }
            if !notchless.isEmpty {
                SettingsRow(symbol: "arrow.left.and.right", title: "Sideways Offset", subtitle: room > 0 ? nil : "This display is too narrow to move the notch") {
                    HStack {
                        Slider(value: Binding(get: { store.state.preferences.notchOffsetX ?? 0 }, set: { store.state.preferences.notchOffsetX = $0 == 0 ? nil : $0 }), in: -max(room, 1)...max(room, 1), step: 10)
                            .frame(width: 180).disabled(room <= 0)
                        Text("\(Int(store.state.preferences.notchOffsetX ?? 0)) pt").font(.system(size: 12)).monospacedDigit().frame(width: 52, alignment: .trailing)
                    }
                }
                SettingsRow(symbol: "capsule", title: "Pill Width", divider: false) {
                    HStack {
                        Slider(value: Binding(get: { NotchPlacement.pillWidth(store.state.preferences.pillWidth) }, set: { store.state.preferences.pillWidth = $0 == NotchPlacement.defaultPillWidth ? nil : $0 }),
                               in: NotchPlacement.pillWidths, step: 10).frame(width: 180)
                        Text("\(Int(NotchPlacement.pillWidth(store.state.preferences.pillWidth))) pt").font(.system(size: 12)).monospacedDigit().frame(width: 52, alignment: .trailing)
                    }
                }
            }
        }
        SettingsSection(title: "Touchscreen (Experimental)", footer: "Untested on touchscreen MacBook Pros: Apple hasn't published the Dynamic Island's geometry, so this may not work as intended. It keeps a tappable handle visible, enlarges buttons, adds a Close button and turns off close-on-mouse-leave. Off by default. If something is wrong, copy the screen report and share it in an issue.") {
            SettingsRow(symbol: "hand.tap", title: "Touch Layout", subtitle: "Bigger tap targets and a visible handle") { SettingsSwitch(isOn: optional(\.touchMode, false)) }
            SettingsRow(symbol: "doc.on.clipboard", title: "Screen Report", subtitle: "Copies display sizes and notch measurements", divider: false) {
                SettingsButton(title: "Copy Report") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(NotchScreens.report(), forType: .string) }
            }
        }
    }
    private var shortcuts: some View {
        SettingsPage(title: "Keyboard Shortcuts", subtitle: "Open, close and move between modules") {
            SettingsSection(title: "Global Shortcuts", footer: "Work in any app. Click a shortcut, then press the keys you want (Esc cancels, Delete clears). Use ⌃, ⌥ or ⌘ so it doesn't get in the way of typing.") {
                ForEach(Array(ShortcutAction.allCases.enumerated()), id: \.element) { index, action in
                    SettingsRow(symbol: action.symbol, title: action.title, subtitle: action.detail, divider: index < ShortcutAction.allCases.count - 1) {
                        ShortcutRecorder(action: action, store: store)
                    }
                }
            }
            SettingsSection(title: "In the Notch") {
                shortcut("escape", "Close the notch", "Esc")
                shortcut("number", "Switch module while the notch has focus", "⌘1 to ⌘9")
                shortcut("hand.draw", "Switch module", "Two-finger swipe", divider: false)
            }
            SettingsSection(title: "Links", footer: "Use these from Shortcuts, Raycast or Terminal with the open command.") {
                shortcut("link", "Open, close or toggle", "opennotch://open · close · toggle")
                shortcut("link", "Jump to a module", "opennotch://module/media", divider: false)
            }
        }
    }
    private func shortcut(_ symbol: String, _ title: String, _ keys: String, divider: Bool = true) -> some View {
        SettingsRow(symbol: symbol, title: title, divider: divider) {
            Text(loc(keys)).font(.system(size: 12, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 4)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
        }
    }

    private var privacy: some View {
        SettingsPage(title: "Privacy", subtitle: "Everything stays on this Mac") {
            SettingsSection(title: "On This Mac", footer: "No analytics, account, subscription or background cloud sync. Weather searches go to Open-Meteo; translation runs on this Mac with Apple's Translation.") {
                SettingsRow(symbol: "hourglass", title: "Track App Usage", subtitle: "Screen Time records active app time locally and pauses when idle", divider: false) { SettingsSwitch(isOn: prefs.usageEnabled) }
            }
            SettingsSection(title: "Permissions", footer: "Calendar and Reminders ask when you connect them. Music and Spotify use Automation. Window placement uses Accessibility.") {
                SettingsRow(symbol: "lock.shield", title: "Privacy & Security", subtitle: "Review what OpenNotch can access", divider: false) {
                    SettingsButton(title: "Open") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")!) }
                }
            }
            SettingsSection(title: "Screenshots and Recording", footer: "Best effort. macOS honors this for screenshots and most recorders, but some screen-sharing apps on macOS 15 and later can still capture it. If yours does, use Hide Notch in the menu bar instead.") {
                SettingsRow(symbol: "rectangle.on.rectangle.slash", title: "Hide from Screenshots and Screen Recording", subtitle: "Leaves the notch, peeks and eye-break overlay out of captures and screen sharing", divider: false) {
                    SettingsSwitch(isOn: Binding(get: { store.state.preferences.hideFromCapture ?? false }, set: { store.state.preferences.hideFromCapture = $0 ? true : nil }))
                }
            }
        }
    }

    private var layout: some View {
        SettingsPage(title: "Layout", subtitle: "The switcher, size and look of the open notch") {
            SettingsSection(title: "Switcher", footer: "The switcher under the open notch shows every module you turn on, in this order. Drag the handle to reorder it, or drag its icons right in the notch. Turn a module off to hide it; it keeps its data and comes back when you turn it on.") {
                ModuleOrderList(shown: store.state.preferences.modules, hidden: Module.allCases.filter { !store.state.preferences.modules.contains($0) },
                                enabledBinding: enabledBinding, commit: commitLayout)
            }
            SettingsSection(title: "Size") {
                SettingsRow(symbol: "arrow.left.and.right", title: "Dashboard Width", subtitle: "Other modules use their own widths", divider: false) {
                    HStack {
                        Slider(value: prefs.width, in: NotchLayout.minDashboardWidth...NotchLayout.maxDashboardWidth, step: 10).frame(width: 180)
                        Text("\(Int(store.state.preferences.width)) pt").font(.system(size: 12)).monospacedDigit().frame(width: 52, alignment: .trailing)
                    }
                }
            }
            appearanceSection
        }
    }

    private var activities: some View {
        let order = ActivityRotation.normalized(store.state.preferences.activityOrder)
        return SettingsPage(title: "Live Activities", subtitle: "What the collapsed notch shows, and how it rotates") {
            SettingsSection(title: "Peeks", footer: "A new track, a device connecting, the charger, an agent finishing or a meeting about to start briefly swells the notch into a card. Click it to open that module. Turning an activity off below also silences its peeks.") {
                SettingsRow(symbol: "capsule.portrait", title: "Peek on Events", subtitle: "Grow the collapsed notch for a moment when something happens") {
                    SettingsSwitch(isOn: optional(\.peeksEnabled, true))
                }
                SettingsRow(symbol: "speaker.wave.2", title: "Replace the Volume and Brightness HUD", subtitle: HUDService.permitted ? "The volume, mute and brightness keys show in the notch instead of the macOS overlay" : "Needs Accessibility and Input Monitoring access to take over those keys", divider: false) {
                    HStack(spacing: 8) {
                        if !HUDService.permitted && (store.state.preferences.replaceSystemHUD ?? false) { SettingsButton(title: "Allow", prominent: true) { HUDService.requestAccess() } }
                        SettingsSwitch(isOn: Binding(get: { store.state.preferences.replaceSystemHUD ?? false }, set: { on in
                            store.state.preferences.replaceSystemHUD = on ? true : nil
                            if on && !HUDService.permitted { HUDService.requestAccess() }
                        }))
                    }
                }
            }
            SettingsSection(title: "Rotation", footer: "Approvals and device connections always take over. Everything else rotates in the order below.") {
                SettingsRow(symbol: "clock.arrow.2.circlepath", title: "Rotation Interval", subtitle: "How long each activity stays before the next") {
                    PillPicker(selection: optional(\.activityInterval, 5), options: [(3, "3s"), (5, "5s"), (8, "8s"), (12, "12s")])
                }
                SettingsRow(symbol: "rectangle.2.swap", title: "Transition", subtitle: "How one activity replaces the next", divider: false) {
                    PillPicker(selection: optional(\.activityTransition, .slide), options: ActivityTransition.allCases.map { ($0, $0.title) })
                }
            }
            SettingsSection(title: "Activities") {
                ForEach(Array(order.enumerated()), id: \.element) { index, activity in
                    SettingsRow(symbol: activity.symbol, title: activity.title, divider: index < order.count - 1) {
                        HStack(spacing: 6) {
                            Button { moveActivity(activity, by: -1) } label: { Image(systemName: "chevron.up") }.buttonStyle(.pressable).disabled(index == 0).help("Show earlier")
                            Button { moveActivity(activity, by: 1) } label: { Image(systemName: "chevron.down") }.buttonStyle(.pressable).disabled(index == order.count - 1).help("Show later")
                            SettingsSwitch(isOn: Binding(get: { !(store.state.preferences.activityDisabled ?? []).contains(activity) }, set: { on in
                                var disabled = Set(store.state.preferences.activityDisabled ?? [])
                                if on { disabled.remove(activity) } else { disabled.insert(activity) }
                                store.state.preferences.activityDisabled = CollapsedActivity.allCases.filter(disabled.contains)
                            }))
                        }
                    }
                }
            }
            resetRow { store.state.preferences.activityOrder = nil; store.state.preferences.activityDisabled = nil
                store.state.preferences.activityInterval = nil; store.state.preferences.activityTransition = nil }
        }
    }
    private var dropActions: some View {
        let enabled = DropTile.visible(store.state.preferences.dropTiles)
        let ordered = enabled + DropTile.allCases.filter { !enabled.contains($0) }
        return SettingsPage(title: "Drop Actions", subtitle: "Tiles that appear while you drag files onto the notch") {
            SettingsSection(title: "Layout", footer: "Dropping anywhere outside a tile keeps the files on the Shelf.") {
                SettingsRow(symbol: "square.grid.2x2", title: "Rows", subtitle: "Show tiles in one or two rows", divider: false) {
                    PillPicker(selection: optional(\.dropTileRows, 1), options: [(1, "One"), (2, "Two")])
                }
            }
            SettingsSection(title: "Tiles", footer: "Trash moves items to the Trash; nothing is deleted. To JPEG and Zip save next to the originals.") {
                ForEach(Array(ordered.enumerated()), id: \.element) { index, tile in
                    SettingsRow(symbol: tile.symbol, title: tile.title, divider: index < ordered.count - 1) {
                        HStack(spacing: 6) {
                            if let position = enabled.firstIndex(of: tile) {
                                Button { moveTile(tile, by: -1) } label: { Image(systemName: "chevron.up") }.buttonStyle(.pressable).disabled(position == 0)
                                Button { moveTile(tile, by: 1) } label: { Image(systemName: "chevron.down") }.buttonStyle(.pressable).disabled(position == enabled.count - 1)
                            }
                            SettingsSwitch(isOn: Binding(get: { enabled.contains(tile) }, set: { on in
                                var tiles = enabled
                                if on { tiles.append(tile) } else if tiles.count > 1 { tiles.removeAll { $0 == tile } }
                                store.state.preferences.dropTiles = tiles
                            }))
                        }
                    }
                }
            }
            resetRow { store.state.preferences.dropTiles = nil; store.state.preferences.dropTileRows = nil }
        }
    }
    private var snapZones: some View {
        let chosen = Set(store.snapZones.map(\.id))
        let customs = store.state.preferences.customSnapZones ?? []
        return SettingsPage(title: "Snap Zones", subtitle: "Drag a window to the top of the screen, then release it over a layout") {
            SettingsSection(title: "Snap Zones", footer: "Uses Accessibility to move windows. Nothing is checked until a drag reaches the top of the screen.") {
                SettingsRow(symbol: "rectangle.split.3x1", title: "Drag to Snap", subtitle: "Show layouts in the notch while dragging a window upward") {
                    SettingsSwitch(isOn: optional(\.snapZonesEnabled, true))
                }
                SettingsRow(symbol: "arrow.up.to.line", title: "Activation Distance", subtitle: "How close to the top the pointer must get") {
                    PillPicker(selection: optional(\.snapHintHeight, 24), options: [(12, "Small"), (24, "Default"), (48, "Large")])
                }
                SettingsRow(symbol: "lock.shield", title: "Accessibility", subtitle: AXIsProcessTrusted() ? "Allowed" : "Needed to move windows", divider: false) {
                    if !AXIsProcessTrusted() { SettingsButton(title: "Allow", prominent: true) { store.snap.requestAccess() } }
                }
            }
            SettingsSection(title: "Layouts") {
                ForEach(Array(SnapLayout.allCases.enumerated()), id: \.element) { index, layout in
                    SettingsRow(symbol: "rectangle.dashed", title: layout.title, divider: index < SnapLayout.allCases.count - 1) {
                        SettingsSwitch(isOn: Binding(get: { chosen.contains(layout.rawValue) }, set: { setSnapZone(layout.rawValue, on: $0) }))
                    }
                }
            }
            SettingsSection(title: "Custom Zones", footer: "Zones you draw are shown after the built-in layouts while dragging a window, and fill the usable screen below the menu bar.") {
                ForEach(Array(customs.enumerated()), id: \.element.id) { index, zone in
                    SettingsRow(symbol: "rectangle.dashed.badge.record", title: zone.displayName, divider: true) {
                        HStack(spacing: 10) {
                            TextField(loc("Zone name"), text: Binding(get: { zone.name }, set: { name in
                                guard var all = store.state.preferences.customSnapZones, all.indices.contains(index) else { return }
                                all[index].name = name; store.state.preferences.customSnapZones = all
                            })).textFieldStyle(.plain).padding(.horizontal, 10).padding(.vertical, 4).background(.white.opacity(0.08), in: Capsule()).frame(width: 130)
                            SettingsSwitch(isOn: Binding(get: { chosen.contains(zone.zoneID) }, set: { setSnapZone(zone.zoneID, on: $0) }))
                            Button { removeCustomSnapZone(zone) } label: { Image(systemName: "trash").foregroundStyle(.secondary) }.buttonStyle(.pressable).help("Delete zone")
                        }
                    }
                }
                SnapZoneEditor(store: store)
            }
            resetRow { store.state.preferences.snapZonesEnabled = nil; store.state.preferences.snapZoneLayouts = nil; store.state.preferences.snapHintHeight = nil; store.state.preferences.customSnapZones = nil }
        }
    }
    /// Turns a snap zone on or off, always keeping at least one.
    private func setSnapZone(_ id: String, on: Bool) {
        var ids = Set(store.snapZones.map(\.id))
        if on { ids.insert(id) } else if ids.count > 1 { ids.remove(id) }
        store.state.preferences.snapZoneLayouts = Array(ids)
    }
    private func removeCustomSnapZone(_ zone: CustomSnapZone) {
        store.state.preferences.customSnapZones = (store.state.preferences.customSnapZones ?? []).filter { $0.id != zone.id }
        if store.state.preferences.customSnapZones?.isEmpty == true { store.state.preferences.customSnapZones = nil }
        var ids = Set(store.snapZones.map(\.id)); ids.remove(zone.zoneID)
        store.state.preferences.snapZoneLayouts = ids.isEmpty ? nil : Array(ids)
    }
    private func moveTile(_ tile: DropTile, by offset: Int) {
        var tiles = DropTile.visible(store.state.preferences.dropTiles)
        guard let index = tiles.firstIndex(of: tile), tiles.indices.contains(index + offset) else { return }
        tiles.swapAt(index, index + offset); store.state.preferences.dropTiles = tiles
    }
    private func moveActivity(_ activity: CollapsedActivity, by offset: Int) {
        var order = ActivityRotation.normalized(store.state.preferences.activityOrder)
        guard let index = order.firstIndex(of: activity), order.indices.contains(index + offset) else { return }
        order.swapAt(index, index + offset); store.state.preferences.activityOrder = order
    }
    private var about: some View {
        SettingsPage(title: "About", subtitle: "OpenNotch \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")") {
            SettingsSection(title: "Independent and Open Source") {
                SettingsRow(symbol: "chevron.left.forwardslash.chevron.right", title: "No subscription, no license key", subtitle: "OpenNotch is free, open source and independent: no account, no telemetry, and no code or artwork from other apps.", divider: false) { EmptyView() }
            }
            SettingsSection(title: "Changes") {
                SettingsRow(symbol: "checklist", title: "What's new", subtitle: "See docs/CHANGES.md in the repository", divider: false) { EmptyView() }
            }
        }
    }

    // MARK: Module pages
    static let descriptions: [Module: String] = [
        .dashboard: "Your central hub for widgets, shortcuts and app launching. Save profiles for different parts of the day.",
        .media: "Now Playing from any app, with transport, scrubbing, shuffle, repeat and AirPlay.",
        .calendar: "This week's events with join links and a Monday-first week strip.",
        .todo: "Local tasks with due dates, plus Apple Reminders.",
        .notes: "Quick capture and scratchpad notes, stored locally.",
        .pomodoro: "Timed work and break sessions.",
        .dayProgress: "Every event of your day on one timeline.",
        .screenTime: "Local app usage for today.",
        .health: "Water, movement and mindful minutes.",
        .weather: "Current conditions and a 7-day forecast from Open-Meteo.",
        .shelf: "A drop zone for files you want to keep close.",
        .snap: "Move the frontmost window into halves, thirds or quarters.",
        .bluetooth: "Connected Bluetooth devices at a glance.",
        .system: "CPU, GPU, memory, network, disk and battery, sampled only while visible.",
        .translation: "Translate text on this Mac with Apple's built-in Translation. No key or account.",
        .code: "Open pull requests and issues from GitHub, GitLab, Bitbucket and Jira.",
        .notifications: "Banners from other apps, shown as a peek and kept in a short list.",
        .agents: "Claude Code and Codex sessions, approvals, and one-click launch in the app or Terminal."
    ]
    private func modulePage(_ module: Module) -> some View {
        SettingsPage(title: module.title, subtitle: loc("Configure %@", module.title)) {
            SettingsSection(title: "Module") {
                SettingsRow(symbol: module.symbol, title: module.title, subtitle: Self.descriptions[module], divider: false) { SettingsSwitch(isOn: enabledBinding(module)) }
            }
            moduleSettings(module)
            if let reset = reset(for: module) { resetRow(reset) }
        }
    }
    @ViewBuilder private func moduleSettings(_ module: Module) -> some View {
        switch module {
        case .dashboard:
            SettingsSection(title: "Profiles", footer: "To follow a Focus mode, make a Shortcuts automation (When Focus turns on) that opens opennotch://profile/Work, using the profile's name.") { ProfileSettingsView(store: store) }
            SettingsSection(title: "Widget Arrangement", footer: "Tip: right-click any widget in the notch to replace it.") {
                SettingsRow(symbol: "square.split.1x2", title: "Two Rows", subtitle: "Show a second row of four widgets") {
                    SettingsSwitch(isOn: Binding(get: { store.state.preferences.dashboardRows == 2 }, set: { store.state.preferences.dashboardTwoRows = $0 }))
                }
                ForEach(0..<(store.state.preferences.dashboardRows * 4), id: \.self) { slot in
                    SettingsRow(symbol: "square.grid.2x2", title: loc("%@ slot %d", loc(slot < 4 ? "Top" : "Bottom"), slot % 4 + 1), divider: slot < store.state.preferences.dashboardRows * 4 - 1) {
                        Picker("", selection: Binding(get: { store.state.preferences.dashboardWidgets[slot] }, set: { store.state.preferences.setDashboardWidget($0, at: slot) })) {
                            ForEach(DashboardWidget.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                        }.labelsHidden().frame(width: 170)
                    }
                }
            }
            SettingsSection(title: "Launcher", footer: "Each button can open an app, a web address, or run a shortcut from the Shortcuts app.") {
                ForEach(0..<4, id: \.self) { slot in LauncherSlotRow(store: store, slot: slot) }
            }
            SettingsSection(title: "Quick Toggles", footer: "Pick up to four buttons for the Quick toggles widget. Dark Mode asks once for permission to control System Events.") {
                ForEach(Array(QuickToggle.allCases.enumerated()), id: \.element) { index, toggle in
                    let chosen = store.state.preferences.quickToggleList
                    SettingsRow(symbol: toggle.symbol, title: toggle.title, divider: index < QuickToggle.allCases.count - 1) {
                        SettingsSwitch(isOn: Binding(get: { chosen.contains(toggle) }, set: { on in
                            var list = chosen
                            if on, list.count < QuickToggle.maxShown { list.append(toggle) }
                            else if !on, list.count > 1 { list.removeAll { $0 == toggle } }
                            store.state.preferences.quickToggles = list
                        })).disabled(!chosen.contains(toggle) && chosen.count >= QuickToggle.maxShown)
                    }
                }
            }
        case .media:
            SettingsSection(title: "Playback", footer: "Any app follows macOS Now Playing, including browsers, with no extra permission. Apple Music and Spotify use Automation.") {
                SettingsRow(symbol: "music.note", title: "Media Integration", subtitle: "Show what's playing in the notch and on the dashboard") { SettingsSwitch(isOn: prefs.mediaEnabled) }
                SettingsRow(symbol: "hifispeaker", title: "Player") {
                    PillPicker(selection: prefs.mediaApp, options: [(MediaService.systemSource, "Any app"), ("Music", "Music"), ("Spotify", "Spotify")])
                }
                SettingsRow(symbol: "pause.circle", title: "Hide When Paused", subtitle: "A track paused for a minute leaves the notch until it plays again") {
                    SettingsSwitch(isOn: optional(\.mediaHideWhenPaused, false))
                }
                SettingsRow(symbol: "quote.bubble", title: "Show Lyrics", subtitle: "Synced lyrics in the full player. Off by default: turning it on sends each song's artist, title and length to lrclib.net.", divider: false) {
                    SettingsSwitch(isOn: optional(\.showLyrics, false))
                }
            }
            if store.state.preferences.mediaApp == MediaService.systemSource, case .unavailable(let reason) = store.media.helper {
                SettingsSection(title: "Now Playing Helper", footer: "Music and Spotify keep working through AppleScript. Other apps need the helper, which relies on the Perl that ships with macOS.") {
                    SettingsRow(symbol: "exclamationmark.triangle", title: "Unavailable", subtitle: reason, divider: false) { SettingsButton(title: "Try Again") { Task { await store.media.probeHelper() } } }
                }
            }
            if store.state.preferences.mediaApp == MediaService.systemSource {
                let apps = MediaFilter.listedApps(hidden: store.state.preferences.mediaHiddenApps ?? [], seen: store.state.preferences.mediaSeenApps ?? [])
                SettingsSection(title: "Apps", footer: apps.isEmpty ? "Apps you play music or video in will appear here, so you can keep any of them out of the notch." : "Turn off an app to keep its playback out of the notch, the dashboard and peeks.") {
                    ForEach(Array(apps.enumerated()), id: \.element) { index, id in
                        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
                        SettingsRow(symbol: "app", title: url.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? id, divider: index < apps.count - 1) {
                            SettingsSwitch(isOn: Binding(
                                get: { !(store.state.preferences.mediaHiddenApps ?? []).contains(id) },
                                set: { shown in
                                    var hidden = store.state.preferences.mediaHiddenApps ?? []
                                    hidden.removeAll { $0 == id }
                                    if !shown { hidden.append(id) }
                                    store.state.preferences.mediaHiddenApps = hidden.isEmpty ? nil : hidden
                                }))
                        }
                    }
                }
            }
        case .todo:
            SettingsSection(title: "Display") {
                SettingsRow(symbol: "list.bullet", title: "Compact Rows", subtitle: "Hide the due line under each task") {
                    SettingsSwitch(isOn: Binding(get: { store.state.preferences.todoCompact ?? false }, set: { store.state.preferences.todoCompact = $0 }))
                }
                SettingsRow(symbol: "arrow.up.arrow.down", title: "Sort by Due Date", subtitle: "Turns off when you drag tasks into your own order", divider: false) {
                    SettingsSwitch(isOn: Binding(get: { !(store.state.preferences.todoManualOrder ?? false) }, set: { store.state.preferences.todoManualOrder = !$0 }))
                }
            }
            connections
        case .calendar, .dayProgress:
            connections
        case .pomodoro:
            SettingsSection(title: "Durations", footer: "Every fourth work session is followed by a long break. Drag rows in the notch's Edit mode to reorder them.") {
                stepperRow("briefcase", "Work", \.workMinutes, 1...120)
                stepperRow("cup.and.saucer", "Short Break", \.breakMinutes, 1...60)
                stepperRow("leaf", "Long Break", \.longBreakMinutes, 1...90, divider: false)
            }
            SettingsSection(title: "Completion") {
                SettingsRow(symbol: "rectangle.topthird.inset.filled", title: "Open the Notch", subtitle: "Open the whole notch when a timer finishes (otherwise a quick peek)") { SettingsSwitch(isOn: optional(\.revealTimerCompletion, false)) }
                SettingsRow(symbol: "speaker.wave.2", title: "Sound", divider: false) {
                    Picker("", selection: optional(\.timerSound, "Glass")) { ForEach(["None", "Glass", "Ping", "Pop", "Submarine"], id: \.self) { Text($0) } }.labelsHidden().frame(width: 140)
                }
            }
        case .health:
            SettingsSection(title: "Daily Goals") {
                goalRow("drop", "Water", "glasses", \.waterGoal, store.state.preferences.dailyWaterGoal, 1...30)
                goalRow("figure.walk", "Movement", "breaks", \.breakGoal, store.state.preferences.dailyBreakGoal, 1...30)
                goalRow("brain.head.profile", "Mindful", "minutes", \.mindfulGoalMinutes, store.state.preferences.dailyMindfulGoal, 1...120, divider: false)
            }
            SettingsSection(title: "Eye Breaks", footer: "A soft overlay after a stretch of active use. Stepping away for a minute restarts the count, and finishing the countdown logs a movement break.") {
                SettingsRow(symbol: "eye", title: "Remind Me Every") {
                    Picker("", selection: Binding(get: { store.state.preferences.eyeBreakMinutes ?? 0 }, set: { store.state.preferences.eyeBreakMinutes = $0 == 0 ? nil : $0 })) {
                        Text("Off").tag(0); Text("20 minutes").tag(20); Text("30 minutes").tag(30); Text("45 minutes").tag(45); Text("60 minutes").tag(60)
                    }.labelsHidden().frame(width: 140)
                }
                SettingsRow(symbol: "timer", title: "Countdown") {
                    Stepper("\(store.state.preferences.eyeBreakSeconds ?? 20) seconds", value: Binding(get: { store.state.preferences.eyeBreakSeconds ?? 20 }, set: { store.state.preferences.eyeBreakSeconds = $0 }), in: 10...60, step: 5).font(.system(size: 12)).monospacedDigit()
                }
                SettingsRow(symbol: "eye.circle", title: "Try It Now", divider: false) { SettingsButton(title: "Preview") { store.showEyeBreak() } }
            }
        case .weather:
            SettingsSection(title: "Units", footer: "Pick your city, or use your location, from the search in the Weather module.") {
                SettingsRow(symbol: "thermometer", title: "Temperature", divider: false) { PillPicker(selection: prefs.fahrenheit, options: [(false, "°C"), (true, "°F")]) }
            }
            SettingsSection(title: "Display") {
                SettingsRow(symbol: "cloud.sun", title: "Sky Background", subtitle: "A sky that follows the weather and time of day, drawn once (no animation)") { SettingsSwitch(isOn: optional(\.weatherSky, true)) }
                SettingsRow(symbol: "thermometer.medium", title: "Weather in Dashboard Header", subtitle: "Current temperature next to the profile", divider: false) { SettingsSwitch(isOn: optional(\.headerWeather, true)) }
            }
        case .screenTime:
            SettingsSection(title: "Tracking") {
                SettingsRow(symbol: "hourglass", title: "Track App Usage", subtitle: "Recorded locally; pauses when idle or asleep", divider: false) { SettingsSwitch(isOn: prefs.usageEnabled) }
            }
        case .code:
            SettingsSection(title: "Sources", footer: "Pull requests and merge requests from GitHub, GitLab and Bitbucket, and issues assigned to you in Jira. Nothing is fetched until you add a source.") {
                let sources = store.state.preferences.effectiveCodeSources
                ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                    SettingsRow(symbol: source.host.symbol, title: source.host.title, subtitle: source.isValid ? source.label : "Needs attention", divider: true) {
                        HStack(spacing: 6) {
                            TextField(source.host.namePlaceholder, text: sourceBinding(source.id, \.name)).textFieldStyle(.roundedBorder).frame(width: 170)
                            if source.host.needsBaseURL {
                                TextField(source.host == .jira ? "team.atlassian.net" : "gitlab.com", text: Binding(get: { source.baseURL ?? "" }, set: { setSource(source.id) { $0.baseURL = $1.isEmpty ? nil : $1 }($0) })).textFieldStyle(.roundedBorder).frame(width: 150)
                            }
                            Button { removeSource(source.id) } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain).foregroundStyle(.secondary).help("Remove")
                        }
                    }
                    .id(source.id)
                    if index == sources.count - 1 { EmptyView() }
                }
                SettingsRow(symbol: "plus.circle", title: "Add Source", divider: false) {
                    Menu("Add…") { ForEach(CodeHost.allCases) { host in Button(host.title) { addSource(host) } } }.menuStyle(.borderlessButton).fixedSize()
                }
            }
            let accounts = codeAccounts
            SettingsSection(title: "Credentials", footer: "Optional for public repositories; required for private ones, Jira, and the reviewer filters. Stored in Keychain, and each is sent only to its own server.") {
                ForEach(Array(accounts.enumerated()), id: \.element.account) { index, entry in
                    SettingsRow(symbol: "key", title: entry.title, subtitle: entry.host.credentialHint, divider: index < accounts.count - 1) {
                        HStack {
                            SecureField(Keychain.get(entry.account) == nil ? "Token" : "Saved", text: Binding(get: { codeCredentialDrafts[entry.account] ?? "" }, set: { codeCredentialDrafts[entry.account] = $0 })).textFieldStyle(.roundedBorder).frame(width: 150)
                            SettingsButton(title: "Save") { saveKey(entry.account, value: codeCredentialDrafts[entry.account] ?? ""); codeCredentialDrafts[entry.account] = nil; store.code.reset() }
                            SettingsButton(title: "Remove") { saveKey(entry.account, value: ""); store.code.reset() }
                        }
                    }
                }
            }
        case .notifications:
            SettingsSection(title: "Notification Banners", footer: "macOS has no way to share notifications directly, so OpenNotch reads the banners on screen through Accessibility, like a screen reader. It sees the app, title and text when a banner appears, keeps the last 30 in memory only (never saved, never sent anywhere), and quits reading when you turn this off.") {
                SettingsRow(symbol: "bell.badge", title: "Show Notifications", subtitle: AXIsProcessTrusted() ? "Peek when a banner arrives, and list recent ones" : "Needs Accessibility access") {
                    HStack(spacing: 8) {
                        if !AXIsProcessTrusted() && (store.state.preferences.notificationsEnabled ?? false) { SettingsButton(title: "Allow", prominent: true) { store.snap.requestAccess() } }
                        SettingsSwitch(isOn: Binding(get: { store.state.preferences.notificationsEnabled ?? false }, set: { on in
                            store.state.preferences.notificationsEnabled = on ? true : nil
                            if on && !AXIsProcessTrusted() { store.snap.requestAccess() }
                        }))
                    }
                }
                SettingsRow(symbol: "text.alignleft", title: "Show Message Text", subtitle: "Off shows only the app name (useful when sharing your screen)", divider: false) {
                    SettingsSwitch(isOn: optional(\.notificationShowText, true))
                }
            }
            let apps = NotificationApps.listed(hidden: store.state.preferences.notificationHiddenApps ?? [], seen: store.state.preferences.notificationSeenApps ?? [])
            SettingsSection(title: "Apps", footer: apps.isEmpty ? "Apps that send notifications will appear here as they do, so you can silence any of them in the notch." : "Turn an app off to keep its notifications out of the notch.") {
                ForEach(Array(apps.enumerated()), id: \.element) { index, app in
                    SettingsRow(symbol: "app", title: app, divider: index < apps.count - 1) {
                        SettingsSwitch(isOn: Binding(get: { !(store.state.preferences.notificationHiddenApps ?? []).contains(app) }, set: { shown in
                            var hidden = store.state.preferences.notificationHiddenApps ?? []
                            hidden.removeAll { $0 == app }
                            if !shown { hidden.append(app) }
                            store.state.preferences.notificationHiddenApps = hidden.isEmpty ? nil : hidden
                        }))
                    }
                }
            }
        case .agents:
            SettingsSection(title: "Coding Agents", footer: "OpenNotch adds its hooks to ~/.claude/settings.json or ~/.codex/hooks.json and keeps a backup next to each. Status travels over a private local socket; nothing leaves your Mac. Codex asks you to review new hooks once: run /hooks in Codex and trust OpenNotch.") {
                ForEach(Array(store.agents.visibleAgents.enumerated()), id: \.element) { index, agent in
                    SettingsRow(symbol: agent == .claude ? "terminal" : (agent == .codex ? "chevron.left.forwardslash.chevron.right" : "cursorarrow.rays"), title: agent == .cursor ? "Cursor (Beta)" : agent.title,
                                subtitle: store.agents.isConnected(agent) ? "Connected" : "Not connected", divider: index < store.agents.visibleAgents.count - 1) {
                        HStack {
                            SettingsButton(title: store.agents.isConnected(agent) ? "Reconnect" : "Connect", prominent: !store.agents.isConnected(agent)) { store.agents.setConnected(agent, true) }
                            if store.agents.isConnected(agent) { SettingsButton(title: "Disconnect") { store.agents.setConnected(agent, false) } }
                        }
                    }
                }
            }
            SettingsSection(title: "New Sessions", footer: "Resuming a recent session always uses Terminal, since only the command line can reopen a session by id. If an app isn't installed, Terminal is used instead.") {
                SettingsRow(symbol: "plus.app", title: "Open New Sessions In", subtitle: "What the New Claude Code and New Codex session buttons open", divider: false) {
                    PillPicker(selection: Binding(get: { store.state.preferences.agentOpenInApp ?? true },
                                                  set: { store.state.preferences.agentOpenInApp = $0 }),
                               options: [(true, "App"), (false, "Terminal")])
                }
            }
            if let error = store.agents.error { Text(error).font(.system(size: 11)).foregroundStyle(.orange) }
        default: EmptyView()
        }
    }
    @ViewBuilder private var connections: some View {
            SettingsSection(title: "Connections") {
                SettingsRow(symbol: "calendar", title: "Calendar", subtitle: store.calendar.calendarGranted ? "Connected" : "Not connected") {
                    SettingsButton(title: store.calendar.calendarGranted ? "Refresh" : "Connect", prominent: !store.calendar.calendarGranted) {
                        if store.calendar.calendarGranted { store.calendar.refresh() } else { Task { await store.calendar.requestCalendar() } }
                    }
                }
                SettingsRow(symbol: "checklist", title: "Reminders", subtitle: store.calendar.remindersGranted ? "Connected" : "Not connected", divider: false) {
                    SettingsButton(title: store.calendar.remindersGranted ? "Refresh" : "Connect", prominent: !store.calendar.remindersGranted) {
                        if store.calendar.remindersGranted { store.calendar.refresh() } else { Task { await store.calendar.requestReminders() } }
                    }
                }
            }
    }
    private func reset(for module: Module) -> (() -> Void)? {
        switch module {
        case .dashboard: return { store.state.preferences.dashboardSlots = nil; store.state.preferences.dashboardTwoRows = nil; store.state.preferences.launcherBundleIDs = nil }
        case .media: return { store.state.preferences.mediaEnabled = true; store.state.preferences.mediaApp = MediaService.systemSource; store.state.preferences.mediaHiddenApps = nil; store.state.preferences.mediaHideWhenPaused = nil; store.state.preferences.showLyrics = nil }
        case .pomodoro: return {
            let defaults = FocusTimer(); store.state.focus.workMinutes = defaults.workMinutes; store.state.focus.breakMinutes = defaults.breakMinutes; store.state.focus.longBreakMinutes = defaults.longBreakMinutes; store.state.focus.reset()
            store.state.preferences.revealTimerCompletion = nil; store.state.preferences.timerSound = nil; store.state.preferences.focusOrder = nil }
        case .health: return { store.state.preferences.waterGoal = nil; store.state.preferences.breakGoal = nil; store.state.preferences.mindfulGoalMinutes = nil }
        case .weather: return { store.state.preferences.fahrenheit = false; store.state.preferences.weatherSky = nil; store.state.preferences.headerWeather = nil }
        default: return nil
        }
    }
    private func resetRow(_ action: @escaping () -> Void) -> some View {
        SettingsSection(title: "Reset to Defaults") {
            SettingsRow(symbol: "arrow.counterclockwise", title: "Reset to Defaults", subtitle: "Restore this page's settings. Your data is kept.", divider: false) {
                SettingsButton(title: "Reset Defaults") { action(); status = "Defaults restored." }
            }
        }
    }
    private func stepperRow(_ symbol: String, _ title: String, _ key: WritableKeyPath<FocusTimer, Int>, _ range: ClosedRange<Int>, divider: Bool = true) -> some View {
        SettingsRow(symbol: symbol, title: title, divider: divider) {
            Stepper("\(store.state.focus[keyPath: key]) min", value: Binding(get: { store.state.focus[keyPath: key] }, set: { store.state.focus[keyPath: key] = $0 }), in: range)
                .font(.system(size: 12)).monospacedDigit()
        }
    }
    private func goalRow(_ symbol: String, _ title: String, _ unit: String, _ key: WritableKeyPath<Preferences, Int?>, _ value: Int, _ range: ClosedRange<Int>, divider: Bool = true) -> some View {
        SettingsRow(symbol: symbol, title: title, divider: divider) {
            Stepper("\(value) \(unit)", value: Binding(get: { value }, set: { store.state.preferences[keyPath: key] = $0 }), in: range).font(.system(size: 12)).monospacedDigit()
        }
    }
    private func enabledBinding(_ module: Module) -> Binding<Bool> {
        Binding(get: { store.enabled.contains(module) }, set: { on in
            if on { if !store.state.preferences.modules.contains(module) { store.state.preferences.modules.append(module) } }
            else if store.state.preferences.modules.count > 1 {
                store.state.preferences.modules.removeAll { $0 == module }
                if store.selected == module { store.selected = store.enabled[0] }
                if store.state.preferences.defaultModule == module { store.state.preferences.defaultModule = store.enabled[0] }
            }
            store.profileName = "Custom"; store.activeProfileID = nil
        })
    }
    /// One credential row per server in use (or the four providers when there are no sources yet).
    private var codeAccounts: [(account: String, title: String, host: CodeHost)] {
        var seen = Set<String>(); var rows: [(account: String, title: String, host: CodeHost)] = []
        let sources = store.state.preferences.effectiveCodeSources.isEmpty ? CodeHost.allCases.filter { $0 != .jira }.map { CodeSource(host: $0, name: "") } : store.state.preferences.effectiveCodeSources
        for source in sources where seen.insert(source.credentialAccount).inserted { rows.append((source.credentialAccount, source.credentialTitle, source.host)) }
        return rows
    }
    private func addSource(_ host: CodeHost) {
        var sources = store.state.preferences.effectiveCodeSources
        guard sources.count < 8 else { return }
        sources.append(CodeSource(host: host, name: "")); store.state.preferences.codeSources = sources
    }
    private func removeSource(_ id: UUID) {
        store.state.preferences.codeSources = store.state.preferences.effectiveCodeSources.filter { $0.id != id }
        store.code.items.removeAll(); store.code.forceReload()
    }
    private func sourceBinding(_ id: UUID, _ key: WritableKeyPath<CodeSource, String>) -> Binding<String> {
        Binding(get: { store.state.preferences.effectiveCodeSources.first { $0.id == id }?[keyPath: key] ?? "" },
                set: { value in
                    var sources = store.state.preferences.effectiveCodeSources
                    if let i = sources.firstIndex(where: { $0.id == id }) { sources[i][keyPath: key] = value.trimmingCharacters(in: .whitespaces); store.state.preferences.codeSources = sources; store.code.forceReload() }
                })
    }
    private func setSource(_ id: UUID, _ change: @escaping (inout CodeSource, String) -> Void) -> (String) -> Void {
        { value in
            var sources = store.state.preferences.effectiveCodeSources
            if let i = sources.firstIndex(where: { $0.id == id }) { change(&sources[i], value.trimmingCharacters(in: .whitespaces)); store.state.preferences.codeSources = sources; store.code.forceReload() }
        }
    }
    private func saveKey(_ account: String, value: String) {
        do { try Keychain.set(account, value: value); status = value.isEmpty ? "Saved credential removed." : "Saved in macOS Keychain." }
        catch { status = error.localizedDescription }
    }
    private func commitLayout(_ order: [Module]) {
        store.state.preferences.modules = order
        store.profileName = "Custom"; store.activeProfileID = nil
    }
    private func move(_ module: Module, by offset: Int) {
        guard let index = store.state.preferences.modules.firstIndex(of: module) else { return }
        let next = index + offset
        guard store.state.preferences.modules.indices.contains(next) else { return }
        store.state.preferences.modules.swapAt(index, next)
        store.profileName = "Custom"; store.activeProfileID = nil
    }
}

/// One launcher button in Settings: what it does now, and a menu to change it.
struct LauncherSlotRow: View {
    @ObservedObject var store: Store
    let slot: Int
    @State private var shortcuts: [String] = []
    private var item: LauncherItem { store.state.preferences.launcherItems4[slot] }
    private var name: String {
        switch item.kind {
        case .app: return NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.value)?.deletingPathExtension().lastPathComponent ?? item.value
        case .url: return item.value
        case .shortcut: return item.value
        }
    }
    var body: some View {
        SettingsRow(symbol: item.kind == .app ? "app" : (item.kind == .url ? "safari" : "square.2.layers.3d"), title: name, subtitle: item.kind == .app ? nil : (item.kind == .url ? "Web address" : "Shortcut"), divider: slot < 3) {
            Menu("Change…") {
                Button("Choose App…") { store.chooseLauncher(slot: slot) }
                Button("Web Address…") { askAddress() }
                Menu("Run Shortcut") {
                    if shortcuts.isEmpty { Text("No shortcuts found") }
                    ForEach(shortcuts, id: \.self) { shortcut in Button(shortcut) { store.state.preferences.setLauncher(LauncherItem(kind: .shortcut, value: shortcut), at: slot) } }
                }
            }.menuStyle(.borderlessButton).fixedSize()
        }.task { if shortcuts.isEmpty { shortcuts = await store.shortcutNames() } }
    }
    private func askAddress() {
        let alert = NSAlert(); alert.messageText = loc("Open a web address"); alert.informativeText = loc("A page, or a link like mailto: or opennotch://module/media.")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24)); field.placeholderString = "https://example.com"
        alert.accessoryView = field; alert.addButton(withTitle: loc("Save")); alert.addButton(withTitle: loc("Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn, let url = LauncherItem.safeURL(field.stringValue) else { return }
        store.state.preferences.setLauncher(LauncherItem(kind: .url, value: url.absoluteString), at: slot)
    }
}

/// The module stack: the row you drag follows the pointer and the rows it passes slide out of the way, then it
/// settles into its new place. Hidden modules sit dimmed below and can't be dragged.
struct ModuleOrderList: View {
    let shown: [Module]
    let hidden: [Module]
    let enabledBinding: (Module) -> Binding<Bool>
    let commit: ([Module]) -> Void
    @State private var dragging: Module?
    @State private var startIndex = 0
    @State private var travel: CGFloat = 0
    @State private var rowHeight: CGFloat = 62
    /// A module whose switch is sliding off: the row waits for the switch before it moves down.
    @State private var settlingOff: Module?
    @Environment(\.notchReduceMotion) private var reduceMotion

    /// Where the dragged row would land right now.
    private var target: Int { min(shown.count - 1, max(0, Int((CGFloat(startIndex) + travel / rowHeight).rounded()))) }

    var body: some View {
        VStack(spacing: 0) {
            // One list, shown modules first: turning one off slides its row down into the dimmed group (and back up).
            ForEach(Array((shown + hidden).enumerated()), id: \.element) { index, module in
                let visible = index < shown.count
                row(module, visible: visible, divider: index < shown.count + hidden.count - 1)
                    .offset(y: visible ? offset(for: module, at: index) : 0)
                    .zIndex(dragging == module ? 1 : 0)
                    .scaleEffect(dragging == module ? 1.02 : 1)
                    .shadow(color: .black.opacity(dragging == module ? 0.45 : 0), radius: 10, y: 4)
                    .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.85), value: dragging == module ? 0 : target)
                    .background(index == 0 ? GeometryReader { proxy in Color.clear.onAppear { rowHeight = proxy.size.height } } : nil)
            }
        }.animation(reduceMotion ? nil : .snappy(duration: 0.4), value: shown)
    }
    /// Turning a module off lets the switch finish its slide first, then the row moves to the dimmed group.
    private func settleBinding(_ module: Module) -> Binding<Bool> {
        let real = enabledBinding(module)
        return Binding(get: { settlingOff == module ? false : real.wrappedValue }, set: { on in
            if on { settlingOff = nil; real.wrappedValue = true; return }
            guard !reduceMotion else { real.wrappedValue = false; return }
            settlingOff = module
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                real.wrappedValue = false
                settlingOff = nil
            }
        })
    }
    private func offset(for module: Module, at index: Int) -> CGFloat {
        guard let dragging else { return 0 }
        if module == dragging { return min(CGFloat(shown.count - 1 - startIndex) * rowHeight, max(-CGFloat(startIndex) * rowHeight, travel)) }
        if startIndex < target, index > startIndex, index <= target { return -rowHeight }
        if startIndex > target, index >= target, index < startIndex { return rowHeight }
        return 0
    }
    private func row(_ module: Module, visible: Bool, divider: Bool) -> some View {
        SettingsRow(symbol: module.symbol, title: module.title, divider: divider) {
            HStack(spacing: 6) {
                SettingsSwitch(isOn: settleBinding(module))
                Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).frame(width: 30, height: 40).contentShape(Rectangle())
                    .opacity(visible ? 1 : 0.25).help(visible ? "Drag to reorder" : "Turn on to reorder")
                    .gesture(visible ? drag(module) : nil)
            }
        }
        .background(dragging == module ? Color(white: 0.16) : .clear)
        .opacity(visible ? 1 : 0.55).animation(reduceMotion ? nil : .smooth(duration: 0.3), value: visible)
        .contextMenu {
            if visible, let index = shown.firstIndex(of: module) {
                Button("Move Up") { commit(StatePolicy.move(shown, module, before: shown[index - 1])) }.disabled(index == 0)
                Button("Move Down") { commit(StatePolicy.move(shown, module, before: index + 2 < shown.count ? shown[index + 2] : nil)) }.disabled(index == shown.count - 1)
            }
        }
    }
    private func drag(_ module: Module) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                if dragging == nil { dragging = module; startIndex = shown.firstIndex(of: module) ?? 0 }
                travel = value.translation.height
            }
            .onEnded { _ in
                let landing = target, from = startIndex
                let end = { () -> Void in
                    if landing != from {
                        // Dropping "before" the row now at the landing spot (or at the end).
                        let others = shown.filter { $0 != module }
                        commit(StatePolicy.move(shown, module, before: landing < others.count ? others[landing] : nil))
                    }
                    dragging = nil; travel = 0
                }
                if reduceMotion { end() } else { withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { end() } }
            }
    }
}
