import SwiftUI
import AppKit
import NotchCore
import UniformTypeIdentifiers
import EventKit

struct NotchView: View {
    @ObservedObject var store: Store
    @ObservedObject var presentation: NotchPresentation
    @Namespace private var dockSelection
    @State private var dockDragging: Module?
    @State private var dockStart = 0
    @State private var dockTravel: CGFloat = 0
    private var notchWidth: CGFloat { presentation.notchWidth }
    private var topInset: CGFloat { presentation.topInset }
    private var expandedWidth: CGFloat { presentation.width }
    private var reduceMotion: Bool { store.state.preferences.reducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private var motion: Animation? {
        let spring = (store.state.preferences.openAnimation ?? .standard).spring
        return reduceMotion ? nil : (presentation.open ? .spring(response: spring.response, dampingFraction: spring.damping) : .easeInOut(duration: (store.state.preferences.hideSpeed ?? .standard).closeDuration))
    }
    /// Gallery only: render the drop tiles as if a drag were in progress.
    var previewDragging = false
    @State private var targeted = false
    @State private var hoverTile: DropTile?
    /// True while a file drag is over the notch or one of its tiles; hides a moment after the drag leaves.
    @State private var dragActive = false
    private func updateDrag() {
        if targeted || hoverTile != nil { dragActive = true; store.setExpanded?(true); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { if !targeted && hoverTile == nil { dragActive = false } }
    }
    var body: some View {
        // The dock is pinned at its final position rather than stacked under the surface, so it never rides
        // the growing edge across the content while the spring runs; it only fades and drops in.
        ZStack(alignment: .top) {
            ZStack(alignment: .top) {
                surfaceBackground
                VStack(spacing: 0) {
                    header.frame(height: topInset)
                    VStack(spacing: 7) {
                        HStack(spacing: 10) {
                            // Unmounted while closed so hidden modules never animate or re-render.
                            // Mounted on hover too, so the module is built before the spring starts (no first-frame hitch).
                            Group { if presentation.open || presentation.hovering { (store.mirrorOn && store.selected == .dashboard ? AnyView(MirrorView(store: store, mirror: store.mirror)) : AnyView(moduleContent)).id(store.selected).transition(.opacity) } }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: store.selected)
                        }
                        if let notice = store.notice {
                            HStack(spacing: 6) { Image(systemName: "info.circle"); Text(notice).lineLimit(2); Spacer(); Button { store.notice = nil } label: { Image(systemName: "xmark") } }
                                .font(.system(size: 10)).foregroundStyle(.secondary).padding(.horizontal, 4)
                        }
                    }.padding(.horizontal, NotchLayout.sideInset).padding(.top, NotchLayout.belowNotch).padding(.bottom, 10).frame(height: presentation.contentHeight)
                }
                .frame(width: expandedWidth)
                .opacity(presentation.open ? 1 : 0)
                .offset(y: presentation.open ? 0 : -8)
                .animation(reduceMotion ? nil : .easeOut(duration: presentation.open ? 0.18 : 0.08).delay(presentation.open ? 0.07 : 0), value: presentation.open)
                .allowsHitTesting(presentation.open).accessibilityHidden(!presentation.open)
                if store.snapDragging && presentation.open {
                    SnapZonesView(store: store)
                        .padding(.horizontal, NotchLayout.sideInset).padding(.bottom, 14).padding(.top, 6)
                        .frame(width: expandedWidth, height: presentation.contentHeight)
                        .background(.black)
                        .padding(.top, topInset)
                        .transition(.opacity)
                }
                if (dragActive || previewDragging) && presentation.open {
                    // Inside the clipped surface so the tiles follow the panel's silhouette.
                    DropTilesView(store: store, hovering: $hoverTile)
                        .padding(.horizontal, NotchLayout.sideInset).padding(.bottom, 14).padding(.top, 6)
                        .frame(width: expandedWidth, height: presentation.contentHeight)
                        .background(.black)
                        .padding(.top, topInset)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
                if presentation.peeking && !presentation.open {
                    PeekCard(store: store, media: store.media)
                        .frame(width: presentation.peekWidth, height: presentation.peekHeight)
                        .padding(.top, topInset - 4)
                        .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.94, anchor: .top)).animation(.easeOut(duration: 0.16).delay(0.05)),
                                                removal: .opacity.animation(.easeOut(duration: 0.1))))
                }
                compactHeader.frame(width: presentation.collapsedWidth, height: topInset)
                    // Like the island, the compact items give way to the card while it peeks.
                    .opacity(presentation.open || presentation.peeking ? 0 : 1)
                    .animation(reduceMotion ? nil : .easeOut(duration: presentation.peeking ? 0.05 : 0.2), value: presentation.peeking)
                    // Leave immediately on open so it never ghosts over the header; return once the surface has shrunk.
                    .animation(reduceMotion ? nil : .easeOut(duration: presentation.open ? 0.06 : 0.16).delay(presentation.open ? 0 : 0.14), value: presentation.open)
                    .allowsHitTesting(!presentation.open).accessibilityHidden(presentation.open)
            }
            .frame(width: presentation.open ? expandedWidth : presentation.collapsedWidth,
                   height: presentation.open ? presentation.surfaceHeight : (presentation.peeking ? topInset + presentation.peekHeight : topInset), alignment: .top)
            .opacity(presentation.concealed && !presentation.hasNotch ? 0 : 1)
            .clipShape(NotchSilhouette(shoulder: shoulder, lowerRadius: lowerRadius))
            .overlay {
                NotchSilhouette(shoulder: shoulder, lowerRadius: lowerRadius)
                    .stroke(LinearGradient(colors: [.clear, .clear, presentation.hovering && !store.state.preferences.expandOnHover ? Theme.accent.opacity(0.8) : Theme.accent.opacity(0.4)], startPoint: .top, endPoint: .bottom),
                            lineWidth: presentation.hovering && !store.state.preferences.expandOnHover ? 1.2 : 0.65)
                    .opacity(presentation.concealed ? 0 : 1)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: presentation.hovering)
                    .allowsHitTesting(false)
            }
            if !presentation.shrunk {
                moduleDock.frame(height: NotchLayout.dockHeight)
                    .padding(.top, presentation.surfaceHeight + NotchLayout.dockGap)
                    .opacity(presentation.open ? 1 : 0).offset(y: presentation.open ? 0 : -16)
                    .animation(reduceMotion ? nil : .easeOut(duration: presentation.open ? 0.18 : 0.08).delay(presentation.open ? 0.10 : 0), value: presentation.open)
                    .allowsHitTesting(presentation.open).accessibilityHidden(!presentation.open)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .id("\(store.state.preferences.accent ?? "")\(store.state.preferences.accentCustom ?? "")") // rebuild so every view picks up a new accent
        .animation(motion, value: presentation.open)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.9), value: presentation.concealed)
        // Island-style: a touch of overshoot when the notch swells for a peek or resizes for a new activity.
        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.8), value: presentation.peeking)
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.8), value: presentation.activity)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.92), value: presentation.width)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.92), value: presentation.contentHeight)
        .environment(\.colorScheme, .dark)
        .environment(\.notchReduceMotion, reduceMotion)
        .environment(\.notchTouchMode, presentation.touchMode)
        .foregroundStyle(.white)
        .font(.system(size: 12))
        .buttonStyle(NotchControlStyle(manualReduceMotion: reduceMotion))
        .contextMenu {
            if store.selected == .media { Button("Refresh Now Playing") { Task { await store.media.reload(app: store.state.preferences.mediaApp) } } }
            if store.selected == .calendar { Button("Refresh Calendars") { store.calendar.refresh() } }
            if store.selected == .agents { Button("Refresh Agents") { store.agents.refreshHookStatus(); store.agents.loadRecent(force: true); store.agents.loadCodexUsage(force: true) } }
            Button("Settings…") { store.showSettings?() }
            Toggle("Keep open", isOn: $store.pinned)
            Button("Collapse") { store.setExpanded?(false) }
        }
        // Dropping anywhere that isn't a tile keeps the files on the Shelf.
        .onDrop(of: [UTType.fileURL], isTargeted: $targeted) { providers in
            DropActions.loadURLs(providers) { urls in store.addFiles(urls) }
            return !providers.isEmpty
        }
        .onChange(of: targeted) { _, _ in updateDrag() }
        .onChange(of: hoverTile) { _, _ in updateDrag() }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: dragActive)
    }
    private var shoulder: CGFloat { presentation.open ? 16 : (presentation.peeking ? 10 : 8) }
    private var lowerRadius: CGFloat { presentation.open ? 34 : (presentation.peeking ? 16 : 12) }
    /// Solid black by default (nothing to re-sample while the surface resizes); Settings > Layout > Appearance can
    /// tint it, fade its bottom edge, or turn on glass, where the camera band stays solid black so it still meets the notch.
    private var surfaceBackground: some View {
        let look = SurfaceAppearance(store.state.preferences)
        return ZStack(alignment: .top) {
            if look.glass { GlassBackdrop() }
            LinearGradient(stops: look.blackStops.map { .init(color: Color.black.opacity($0.opacity), location: $0.location) }, startPoint: .top, endPoint: .bottom)
            LinearGradient(stops: look.tintStops.map { .init(color: Theme.accent.opacity($0.opacity), location: $0.location) }, startPoint: .top, endPoint: .bottom)
            if look.glass { Color.black.frame(height: topInset) }
        }
    }
    private var compactHeader: some View {
        CollapsedActivityView(store: store, media: store.media, system: store.system, devices: store.devices, gap: notchWidth + 12) { activity in
            if presentation.activity != activity { presentation.activity = activity }
        }
            .background(.black)
            .contentShape(Rectangle()).onTapGesture { store.setExpanded?(true) }
    }
    private var header: some View {
        HStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                HeaderTitle(module: store.selected, sessions: store.state.focus.completedSessions)
                HeaderAccessory(store: store)
                Spacer(minLength: 0)
            }
            .padding(.leading, NotchLayout.sideInset + 2)
            .frame(width: (expandedWidth - notchWidth - 12) / 2)
            Color.clear.frame(width: notchWidth + 12)
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                HeaderControls(store: store)
            }.padding(.trailing, NotchLayout.sideInset)
                .frame(width: (expandedWidth - notchWidth - 12) / 2)
        }
    }
    /// The switcher: every enabled module in a dark capsule below the panel, in the order set in Settings → Layout. Drag an icon sideways to reorder;
    /// the icons it passes slide over and it settles into the gap.
    private var moduleDock: some View {
        let pinned = store.state.preferences.dock
        let width = min(CGFloat(pinned.count) * dockStep + 16, presentation.width - 20)
        return ScrollViewReader { proxy in ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 4) {
            ForEach(Array(pinned.enumerated()), id: \.element) { index, module in
                Image(systemName: module.symbol).font(.system(size: 14)).frame(width: dockStep - 4, height: 28).id(module)
                    .foregroundStyle(store.selected == module ? Theme.onAccent : .white.opacity(0.62))
                    .background {
                        if store.selected == module { Capsule().fill(Theme.accent).matchedGeometryEffect(id: "selected-module", in: dockSelection) }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { store.select(module) }
                    .offset(x: dockOffset(module, at: index, count: pinned.count))
                    .zIndex(dockDragging == module ? 1 : 0)
                    .scaleEffect(dockDragging == module ? 1.12 : 1)
                    .shadow(color: .black.opacity(dockDragging == module ? 0.5 : 0), radius: 6, y: 2)
                    .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.85), value: dockDragging == module ? 0 : dockTarget(count: pinned.count))
                    .gesture(dockDrag(module, in: pinned))
                    .help(module.title).accessibilityLabel(module.title).accessibilityAddTraits(.isButton)
                    .accessibilityAction { store.select(module) }
            }
        }.padding(.horizontal, 8).padding(.vertical, 3) }
            .onAppear { proxy.scrollTo(store.selected, anchor: .center) }
            .onChange(of: store.selected) { _, module in withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { proxy.scrollTo(module, anchor: .center) } }
        }
            .frame(width: width)
            .notchAnimation(.snappy(duration: 0.35), value: pinned)
            .background(Color(white: 0.09).opacity(0.94), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.10), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
            .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: store.selected)
    }
    private var dockStep: CGFloat { CGFloat(TouchLayout.dockStep(touch: presentation.touchMode)) }
    private func dockTarget(count: Int) -> Int { min(count - 1, max(0, Int((CGFloat(dockStart) + dockTravel / dockStep).rounded()))) }
    private func dockOffset(_ module: Module, at index: Int, count: Int) -> CGFloat {
        guard let dockDragging else { return 0 }
        let target = dockTarget(count: count)
        if module == dockDragging { return min(CGFloat(count - 1 - dockStart) * dockStep, max(-CGFloat(dockStart) * dockStep, dockTravel)) }
        if dockStart < target, index > dockStart, index <= target { return -dockStep }
        if dockStart > target, index >= target, index < dockStart { return dockStep }
        return 0
    }
    private func dockDrag(_ module: Module, in pinned: [Module]) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                if dockDragging == nil { dockDragging = module; dockStart = pinned.firstIndex(of: module) ?? 0 }
                dockTravel = value.translation.width
            }
            .onEnded { _ in
                let landing = dockTarget(count: pinned.count), from = dockStart
                let end = { () -> Void in
                    if landing != from {
                        let others = pinned.filter { $0 != module }
                        store.state.preferences.modules = StatePolicy.move(pinned, module, before: landing < others.count ? others[landing] : nil)
                        store.profileName = "Custom"; store.activeProfileID = nil
                    }
                    dockDragging = nil; dockTravel = 0
                }
                if reduceMotion { end() } else { withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) { end() } }
            }
    }
    @ViewBuilder private var moduleContent: some View {
        switch store.selected {
        case .dashboard: DashboardView(store: store)
        case .media: MediaView(service: store.media, store: store)
        case .calendar: AgendaView(service: store.calendar, store: store)
        case .todo: TodoView(store: store, calendar: store.calendar)
        case .notes: NotesView(store: store)
        case .pomodoro: FocusView(store: store)
        case .dayProgress: DayView(store: store, calendar: store.calendar)
        case .screenTime: UsageView(store: store)
        case .health: HealthView(store: store)
        case .weather: WeatherView(service: store.weather, store: store)
        case .shelf: ShelfView(store: store)
        case .snap: SnapView(store: store, service: store.snap)
        case .bluetooth: BluetoothView(service: store.devices, preview: store.isPreview)
        case .system: SystemView(service: store.system, preview: store.isPreview, fahrenheit: store.state.preferences.fahrenheit)
        case .translation: TranslationView(service: store.translator, store: store)
        case .code: CodeView(service: store.code, store: store)
        case .agents: AgentsView(service: store.agents, store: store)
        case .notifications: NotificationsView(service: store.notifications, store: store)
        }
    }
}
struct NotchSilhouette: Shape {
    var shoulder: CGFloat
    var lowerRadius: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(shoulder, lowerRadius) }
        set { shoulder = newValue.first; lowerRadius = newValue.second }
    }
    func path(in rect: CGRect) -> Path {
        let s = min(shoulder, rect.height / 3)
        let r = min(lowerRadius, (rect.height - s) / 2)
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: s, y: s), control1: CGPoint(x: s, y: 0), control2: CGPoint(x: s, y: 0))
        p.addLine(to: CGPoint(x: s, y: h - r))
        p.addQuadCurve(to: CGPoint(x: s + r, y: h), control: CGPoint(x: s, y: h))
        p.addLine(to: CGPoint(x: w - s - r, y: h))
        p.addQuadCurve(to: CGPoint(x: w - s, y: h - r), control: CGPoint(x: w - s, y: h))
        p.addLine(to: CGPoint(x: w - s, y: s))
        p.addCurve(to: CGPoint(x: w, y: 0), control1: CGPoint(x: w - s, y: 0), control2: CGPoint(x: w - s, y: 0))
        p.closeSubpath()
        return p
    }
}
/// 28 pt rounded-square header control: a soft fill with a hairline edge, and an accent fill when it marks a mode that is on.
struct CircleButton: View {
    var symbol: String
    var help: String
    var active = false
    /// Tinted glyph for a mode that is on (e.g. the Reminders check), without the white "active" fill.
    var tint: Color? = nil
    var action: () -> Void
    @Environment(\.notchTouchMode) private var touch
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).symbolRenderingMode(.monochrome).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(active ? Theme.onAccent : (tint ?? .white))
                .frame(width: 28, height: 28)
                .background(active ? AnyShapeStyle(Theme.accent) : (tint.map { AnyShapeStyle($0.opacity(0.22)) } ?? AnyShapeStyle(.white.opacity(0.09))), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(active ? .clear : Theme.hairline, lineWidth: 0.5))
                // Touch: grow the tap area to 36 pt without changing how the button looks.
                .frame(width: CGFloat(TouchLayout.hitSize(visible: 28, touch: touch)), height: CGFloat(TouchLayout.hitSize(visible: 28, touch: touch)))
                .contentShape(RoundedRectangle(cornerRadius: touch ? 0 : 9, style: .continuous))
        }.buttonStyle(.pressable).help(loc(help)).accessibilityLabel(loc(help))
    }
}
extension HeaderControls {
    var searchButton: some View {
        CircleButton(symbol: store.searching ? "xmark" : "magnifyingglass", help: store.searching ? "Close search" : "Search", active: store.searching) {
            store.searching.toggle(); if !store.searching { store.searchQuery = "" }
        }
    }
}
/// Compact segmented control for the header (Week / Month / List).
struct MiniSegmented: View {
    @Binding var selection: Int
    var options: [String]
    @Namespace private var pill
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                Button { withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { selection = index } } label: {
                    Text(loc(options[index])).font(.system(size: 11, weight: .semibold)).padding(.horizontal, 10).frame(height: 24)
                        .foregroundStyle(selection == index ? Theme.onAccent : .white.opacity(0.7))
                        .background { if selection == index { Capsule().fill(Theme.accent).matchedGeometryEffect(id: "seg", in: pill) } }
                        .contentShape(Capsule())
                }.buttonStyle(.plain)
            }
        }.padding(2).background(.white.opacity(0.1), in: Capsule()).fixedSize()
    }
}
/// Previous / next arrows joined in one capsule.
struct StepperPair: View {
    var previous: String
    var next: String
    var step: (Int) -> Void
    var body: some View {
        HStack(spacing: 0) {
            Button { step(-1) } label: { Image(systemName: "chevron.left").frame(width: 26, height: 28).contentShape(Rectangle()) }.buttonStyle(.pressable).help(previous)
            Rectangle().fill(.white.opacity(0.12)).frame(width: 1, height: 14)
            Button { step(1) } label: { Image(systemName: "chevron.right").frame(width: 26, height: 28).contentShape(Rectangle()) }.buttonStyle(.pressable).help(next)
        }.font(.system(size: 11, weight: .bold)).background(.white.opacity(0.13), in: Capsule())
    }
}
/// Circular info button with a short popover about the module.
struct InfoButton: View {
    var module: Module
    var tip: String
    @State private var showing = false
    var body: some View {
        CircleButton(symbol: "info", help: "About \(module.title)") { showing.toggle() }
            .popover(isPresented: $showing, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(module.title, systemImage: module.symbol).font(.system(size: 13, weight: .semibold))
                    Text(SettingsView.descriptions[module] ?? "").font(.system(size: 12))
                    Text(tip).font(.system(size: 11)).foregroundStyle(.secondary)
                }.padding(14).frame(width: 280, alignment: .leading)
            }
    }
}
/// Search capsule shown in the header while a module's search is open.
struct HeaderSearchField: View {
    @ObservedObject var store: Store
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            TextField(store.selected == .calendar ? "Search events" : store.selected == .notes ? "Search notes" : "Search tasks", text: $store.searchQuery)
                .textFieldStyle(.plain).font(.system(size: 11)).focused($focused)
                .onExitCommand { store.searching = false; store.searchQuery = "" }
        }.padding(.horizontal, 9).padding(.vertical, 4).frame(width: 140).background(.white.opacity(0.1), in: Capsule())
            .onAppear { DispatchQueue.main.async { focused = true } }
    }
}
/// "AUTO ⌄" / "ENGLISH ⌄" language pills for the Translation header.
struct LanguageMenu: View {
    @Binding var selection: String
    var includeAuto = false
    var body: some View {
        Menu {
            if includeAuto { Button("Auto-detect") { selection = "Auto" }; Divider() }
            ForEach(translationLanguages, id: \.self) { language in Button(language) { selection = language } }
        } label: {
            HStack(spacing: 6) {
                Text(loc(selection)).font(.system(size: 12, weight: .semibold))
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }.padding(.horizontal, 12).frame(height: 28).background(.white.opacity(0.1), in: Capsule())
        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    }
}
/// Source app (icon + name) in a pill, plus a home button that brings the player forward.
struct MediaSourcePill: View {
    @ObservedObject var media: MediaService
    var body: some View {
        HStack(spacing: 2) {
            HStack(spacing: 6) {
                if let icon = media.sourceIcon { Image(nsImage: icon).resizable().frame(width: 16, height: 16) }
                else { Image(systemName: "music.note").font(.system(size: 10)) }
                Text(media.sourceName).font(.system(size: 11, weight: .semibold)).lineLimit(1)
            }.padding(.leading, 8).padding(.trailing, 10).padding(.vertical, 4).background(.white.opacity(0.08), in: Capsule())
            Button { media.openSource() } label: {
                Image(systemName: "house").font(.system(size: 11, weight: .semibold)).frame(width: 26, height: 22)
            }.buttonStyle(.pressable).help("Open player")
        }.padding(2).background(.white.opacity(0.06), in: Capsule())
    }
}
/// Module title in the header: the module's symbol in the accent color, then its name.
struct HeaderTitle: View {
    var module: Module
    var sessions = 0
    var body: some View {
        if module == .pomodoro {
            // Two lines: the subtitle hangs below the title into the content band.
            HStack(spacing: 6) { Image(systemName: module.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent); text(module.title) }.overlay(alignment: .topLeading) {
                Text("\(sessions) \(sessions == 1 ? "session" : "sessions") today").font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize().offset(y: 19)
            }
        } else { titleRow }
    }
    private var titleRow: some View {
        HStack(spacing: 6) {
            Image(systemName: module.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
            switch module {
            case .todo: text("Todo List")
            case .system: text("System Analytics")
            case .agents:
                text(module.title)
                Text("(Beta)").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            default: text(module.title)
            }
        }.fixedSize()
    }
    private func text(_ title: String) -> some View { Text(title).font(.system(size: 15, weight: .semibold)).lineLimit(1) }
}
/// Module-specific circular header buttons, then Settings. Keep open and Collapse live in the right-click menu.
struct HeaderControls: View {
    @ObservedObject var store: Store
    var body: some View {
        HStack(spacing: 6) {
            switch store.selected {
            case .calendar where store.calendar.calendarGranted:
                MiniSegmented(selection: Binding(get: { store.calendarListMode ? 2 : (store.calendarMonthMode ? 1 : 0) },
                                                 set: { store.calendarMonthMode = $0 == 1; store.calendarListMode = $0 == 2 }),
                              options: ["Week", "Month", "List"])
                    .help("Drag the week strip to change weeks. Events with a meeting link show a Join button.")
                searchButton
                StepperPair(previous: "Previous \(store.calendarMonthMode ? "month" : "week")", next: "Next \(store.calendarMonthMode ? "month" : "week")") { direction in
                    if store.calendarMonthMode { store.calendarDay = Calendar.current.date(byAdding: .month, value: direction, to: store.calendarDay) ?? store.calendarDay }
                    else { store.shiftCalendar(days: 7 * direction) }
                }
            case .todo:
                CircleButton(symbol: store.taskSource == 1 ? "checkmark.circle.fill" : "checkmark.circle", help: store.taskSource == 1 ? "Showing Apple Reminders · click for local tasks" : "Show Apple Reminders", tint: store.taskSource == 1 ? Theme.accent : nil) { store.taskSource = store.taskSource == 1 ? 0 : 1 }
                searchButton
                CircleButton(symbol: "plus", help: "Add a task") { store.requestTaskField() }
            case .media:
                let style = store.state.preferences.mediaVisualizer ?? "bars"
                // One button cycles the visualizer: bars, waveform, off.
                CircleButton(symbol: style == "wave" ? "waveform" : (style == "off" ? "eye.slash" : "chart.bar.fill"),
                             help: style == "bars" ? "Visualizer: bars (click for waveform)" : (style == "wave" ? "Visualizer: waveform (click to hide)" : "Visualizer hidden (click for bars)")) {
                    store.state.preferences.mediaVisualizer = style == "bars" ? "wave" : (style == "wave" ? "off" : "bars")
                }
                InfoButton(module: .media, tip: "Drag the timeline to seek. If a player stops updating, use Refresh in its right-click menu. The compact player (inward arrows) keeps the notch short.")
            case .notes:
                searchButton
                CircleButton(symbol: "trash", help: store.notesTrash ? "Back to notes" : "Trash", tint: store.notesTrash ? .orange : nil) { store.notesTrash.toggle() }
                CircleButton(symbol: "plus", help: "New note") { store.notesTrash = false; store.createNote() }
            case .translation:
                LanguageMenu(selection: $store.translationLanguage)
            case .screenTime:
                CircleButton(symbol: "sidebar.right", help: store.usageSidebarHidden ? "Show insights" : "Hide insights", tint: store.usageSidebarHidden ? Theme.accent : nil) { store.usageSidebarHidden.toggle() }
            case .shelf:
                CircleButton(symbol: "plus", help: "Add files") { store.chooseFiles() }
            case .agents:
                Menu {
                    ForEach(store.agents.visibleAgents) { agent in
                        Button(store.agents.isConnected(agent) ? "Disconnect \(agent.title)" : "Connect \(agent.title)\(agent == .cursor ? " (Beta)" : "")") { store.agents.setConnected(agent, !store.agents.isConnected(agent)) }
                    }
                } label: {
                    HStack(spacing: 5) { Image(systemName: "person.2.fill"); Text("Agents"); Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary) }
                        .font(.system(size: 12, weight: .semibold)).padding(.horizontal, 12).frame(height: 28).background(.white.opacity(0.13), in: Capsule())
                }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            case .notifications:
                if !store.notifications.feed.items.isEmpty { CircleButton(symbol: "trash", help: "Clear all") { store.notifications.clear() } }
            case .dayProgress:
                if let next = store.calendar.events.first(where: { Calendar.current.isDateInToday($0.date) && !$0.allDay && $0.date > store.now }) {
                    Label("Next in \(durationText(next.date.timeIntervalSince(store.now)))", systemImage: "clock")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.85)).padding(.trailing, 4)
                }
                CircleButton(symbol: "sidebar.left", help: store.dayTimelineOnly ? "Show summary" : "Timeline only", tint: store.dayTimelineOnly ? Theme.accent : nil) { store.dayTimelineOnly.toggle() }
            case .pomodoro:
                Button { store.pomodoroEditing.toggle() } label: {
                    Label(store.pomodoroEditing ? "Done" : "Edit", systemImage: store.pomodoroEditing ? "checkmark" : "pencil")
                        .font(.system(size: 12, weight: .semibold)).padding(.horizontal, 12).frame(height: 28)
                        .foregroundStyle(store.pomodoroEditing ? Theme.onAccent : .white)
                        .background(store.pomodoroEditing ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.white.opacity(0.13)), in: Capsule())
                }.buttonStyle(.pressable).help("Change durations and order")
            case .weather:
                if !store.weather.hourly.isEmpty {
                    MiniSegmented(selection: Binding(get: { store.weatherDaily ? 1 : 0 }, set: { store.weatherDaily = $0 == 1 }), options: ["Hourly", "7 Days"])
                }
                MiniSegmented(selection: Binding(get: { store.state.preferences.fahrenheit ? 1 : 0 }, set: { store.state.preferences.fahrenheit = $0 == 1 }), options: ["°C", "°F"])
                    .help("Temperature unit")
            case .dashboard:
                if MirrorService.hasCamera {
                    CircleButton(symbol: store.mirrorOn ? "video.fill" : "video", help: store.mirrorOn ? "Close the mirror" : "Mirror", active: store.mirrorOn) { store.mirrorOn.toggle() }
                }
            default: EmptyView()
            }
            if store.selected == .media {
                CircleButton(symbol: store.mediaCompact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left", help: store.mediaCompact ? "Full player" : "Compact player") { store.mediaCompact.toggle() }
            } else {
                CircleButton(symbol: store.roomy ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", help: store.roomy ? "Compact height" : "More room") { store.roomy.toggle() }
            }
            if store.pinned { CircleButton(symbol: "pin.fill", help: "Kept open · click to release", active: true) { store.pinned = false } }
            CircleButton(symbol: "gearshape.fill", help: "Settings") { store.showSettings?() }
            // Touch has no pointer to leave, so give it an explicit way to close.
            if store.state.preferences.touchMode == true { CircleButton(symbol: "xmark", help: "Close") { store.setExpanded?(false) } }
        }
    }
}
/// Secondary header text or pill next to the module title.
struct HeaderAccessory: View {
    @ObservedObject var store: Store
    var body: some View {
        if store.searching && [.calendar, .todo, .notes].contains(store.selected) { HeaderSearchField(store: store) } else { accessory }
    }
    @ViewBuilder private var accessory: some View {
        switch store.selected {
        case .dashboard:
            HStack(spacing: 6) {
                Menu {
                    ForEach(store.state.preferences.profiles) { profile in Button(profile.displayName) { store.applyProfile(profile) } }
                } label: {
                    HStack(spacing: 5) { Image(systemName: "person.fill").foregroundStyle(.orange); Text(store.profileName); Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary) }
                        .font(.system(size: 11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 4).background(.white.opacity(0.1), in: Capsule())
                }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                if store.state.preferences.headerWeather ?? true, store.state.preferences.weatherPlace != nil, store.state.preferences.width >= 900 { HeaderWeather(store: store, service: store.weather) }
            }
            .onAppear { if store.state.preferences.headerWeather ?? true { store.refreshWeather() } }
        case .media:
            MediaSourcePill(media: store.media)
        case .todo:
            subtitle(store.taskSource == 1 ? loc("%d active reminders", store.calendar.reminders.filter { !$0.isCompleted }.count)
                                           : loc("%d active tasks", store.state.todos.filter { !$0.completed && $0.deletedAt == nil }.count))
        case .pomodoro:
            EmptyView() // subtitle sits under the title (see HeaderTitle)
        case .calendar:
            HStack(spacing: 8) {
                subtitle(store.calendarDay.formatted(.dateTime.month(.wide).year()))
                Button { store.calendarDay = Calendar.current.startOfDay(for: Date()) } label: {
                    Text("Today").font(.system(size: 11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 3).background(.white.opacity(0.1), in: Capsule())
                }.buttonStyle(.pressable).help("Jump to today")
            }
        case .shelf:
            HStack(spacing: 8) {
                subtitle(store.state.shelf.count == 1 ? "1 file" : "\(store.state.shelf.count) files")
            }
        case .dayProgress:
            let today = store.calendar.events.filter { Calendar.current.isDateInToday($0.date) }.count
            subtitle(today == 1 ? "1 item today" : "\(today) items today")
        case .notes:
            let count = store.state.notes.filter { $0.deletedAt == nil }.count
            HStack(spacing: 10) {
                Text("\(count)").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).monospacedDigit()
                Rectangle().fill(.white.opacity(0.2)).frame(width: 1, height: 14)
                HStack(spacing: 0) {
                    pillButton("list.bullet", on: !store.notesListHidden, help: "Show note list") { store.notesListHidden.toggle() }
                    pillButton("textformat.size", on: store.notesLargeText, help: "Larger text") { store.notesLargeText.toggle() }
                }.padding(2).background(.white.opacity(0.08), in: Capsule())
            }
        case .translation:
            LanguageMenu(selection: $store.translationSource, includeAuto: true)
        case .screenTime:
            EmptyView()
        case .agents:
            let active = store.agents.activeCount
            if active > 0 { HStack(spacing: 4) { Circle().fill(.green).frame(width: 6, height: 6); Text(loc("%d active", active)) }.font(.system(size: 11, weight: .medium)).foregroundStyle(.green) }
        default: EmptyView()
        }
    }
    private func pillButton(_ symbol: String, on: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).frame(width: 28, height: 20)
                .foregroundStyle(on ? .white : .white.opacity(0.45))
        }.buttonStyle(.pressable).help(help)
    }
    private func subtitle(_ text: String) -> some View { Text(text).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
}
/// Tactile press for every notch control: a slight shrink and dim, skipped under Reduce Motion.
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Pressable(configuration: configuration) }
    private struct Pressable: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.notchReduceMotion) private var reduceMotion
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label
                .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
                .animation(reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.7), value: configuration.isPressed)
        }
    }
}
extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}
/// The app's Reduce animation setting or the system one, available to every notch view.
private struct NotchReduceMotionKey: EnvironmentKey { static let defaultValue = false }
private struct NotchTouchModeKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var notchTouchMode: Bool {
        get { self[NotchTouchModeKey.self] }
        set { self[NotchTouchModeKey.self] = newValue }
    }
    var notchReduceMotion: Bool {
        get { self[NotchReduceMotionKey.self] }
        set { self[NotchReduceMotionKey.self] = newValue }
    }
}
struct NotchControlStyle: ButtonStyle {
    var manualReduceMotion = false
    func makeBody(configuration: Configuration) -> some View {
        HoverControl(configuration: configuration, manualReduceMotion: manualReduceMotion)
    }
    private struct HoverControl: View {
        let configuration: ButtonStyleConfiguration
        let manualReduceMotion: Bool
        @State private var hovering = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        var body: some View {
            configuration.label
                .contentShape(RoundedRectangle(cornerRadius: 7))
                .background(.white.opacity(configuration.isPressed ? 0.16 : (hovering ? 0.08 : 0)), in: RoundedRectangle(cornerRadius: 7))
                .scaleEffect(configuration.isPressed && !reduceMotion && !manualReduceMotion ? 0.96 : 1)
                .animation(reduceMotion || manualReduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
                .onHover { hovering = $0 }
        }
    }
}
/// The collapsed notch: rotates between live activities (approvals and device events take over),
/// with a quiet idle state. The periodic timeline only runs while two or more activities are live.
struct CollapsedActivityView: View {
    @ObservedObject var store: Store
    @ObservedObject var media: MediaService
    @ObservedObject var system: SystemService
    @ObservedObject var devices: BluetoothService
    private var lastEventBattery: DeviceBattery? {
        guard let event = devices.lastEvent, event.connected else { return nil }
        return devices.battery(address: event.address)
    }
    var gap: CGFloat
    /// Reports what is showing, so the collapsed surface can size itself to it (or hide when nothing is).
    var onActivity: (CollapsedActivity?) -> Void = { _ in }
    @Environment(\.notchReduceMotion) private var reduceMotion
    private var prefs: Preferences { store.state.preferences }
    private func countdown(_ event: AgendaItem) -> String { countdownText(event, at: store.now) }
    private func nextEvent(at date: Date) -> AgendaItem? {
        store.calendar.events.first { !$0.allDay && $0.end > date && $0.date.timeIntervalSince(date) < 15 * 60 }
    }
    private func available(at date: Date) -> Set<CollapsedActivity> {
        var live = Set<CollapsedActivity>()
        if !store.agents.permissions.isEmpty || !store.agents.questions.isEmpty { live.insert(.approval) }
        if store.state.focus.deadline != nil || store.state.focus.pausedRemaining != nil { live.insert(.timer) }
        if prefs.mediaEnabled && media.playing { live.insert(.media) }
        if nextEvent(at: date) != nil { live.insert(.calendar) }
        if let changed = system.chargingChangedAt, date.timeIntervalSince(changed) < PeekLayout.transientSeconds { live.insert(.battery) }
        else if let level = system.battery, level <= 20, !system.charging { live.insert(.battery) }
        if let event = devices.lastEvent, date.timeIntervalSince(event.at) < PeekLayout.transientSeconds { live.insert(.device) }
        return live.subtracting(prefs.activityDisabled ?? [])
    }
    private func current(at date: Date) -> CollapsedActivity? {
        ActivityRotation.pick(available: available(at: date), order: ActivityRotation.normalized(prefs.activityOrder),
                              time: date.timeIntervalSinceReferenceDate, interval: prefs.activityInterval ?? 5)
    }
    var body: some View {
        let live = available(at: Date())
        // Tick only when something has to change on its own: rotation, or a transient event expiring.
        // A just-connected device or charger change shows for a few seconds; tick each second only until it expires
        // (a low battery on its own is steady and must not keep a 1 Hz timer running).
        let transient = live.contains(.device) || (system.chargingChangedAt.map { Date().timeIntervalSince($0) < PeekLayout.transientSeconds } ?? false)
        if transient || live.count > 1 {
            TimelineView(.periodic(from: .now, by: transient ? 1 : (prefs.activityInterval ?? 5))) { context in row(current(at: context.date)) }
        } else { row(current(at: Date())) }
    }
    private var transition: AnyTransition {
        switch prefs.activityTransition ?? .slide {
        case .fade: return .opacity
        case .slide: return .push(from: .bottom)
        case .scale: return .scale(scale: 0.6).combined(with: .opacity)
        }
    }
    private func row(_ activity: CollapsedActivity?) -> some View {
        HStack(spacing: 0) {
            ZStack { leading(activity).id(activity).transition(transition) }.frame(maxWidth: .infinity)
            Color.clear.frame(width: gap)
            ZStack { trailing(activity).id(activity).transition(transition) }.frame(maxWidth: .infinity)
        }.padding(.horizontal, 12).font(.system(size: 10, weight: .semibold)).clipped()
            .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.86), value: activity)
            .onChange(of: activity, initial: true) { _, activity in onActivity(activity) }
    }
    @ViewBuilder private func leading(_ activity: CollapsedActivity?) -> some View {
        switch activity {
        case .approval: StatusDot(status: .waiting)
        case .timer: Image(systemName: "timer").foregroundStyle(Theme.accent)
        case .media:
            if let art = media.artwork { Image(nsImage: art).resizable().scaledToFill().frame(width: 19, height: 19).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous)) }
            else { Image(systemName: "music.note").foregroundStyle(Theme.accent) }
        case .calendar: Image(systemName: "calendar").foregroundStyle(Color(nsColor: nextEvent(at: store.now)?.color ?? .systemBlue))
        case .battery:
            if system.charging { Image(systemName: "bolt.fill").foregroundStyle(.green) }
            else { BatteryGlyph(level: system.battery ?? 20).foregroundStyle(.red) }
        case .device:
            Image(systemName: BluetoothView.symbol(devices.lastEvent?.name ?? "", buds: lastEventBattery?.hasBuds ?? false)).foregroundStyle(devices.lastEvent?.connected == true ? Theme.accent : .secondary)
        case .hud, .notifications: Image(systemName: "speaker.wave.2").foregroundStyle(.secondary)   // peek only
        case nil: Image(systemName: "square.grid.2x2").foregroundStyle(.secondary)
        }
    }
    @ViewBuilder private func trailing(_ activity: CollapsedActivity?) -> some View {
        switch activity {
        case .approval:
            if store.agents.permissions.isEmpty { Text("Question").foregroundStyle(.orange).help("\(store.agents.questions.first?.project ?? "Claude Code") has a question") }
            else { Text("Approve").foregroundStyle(.orange).help("\(store.agents.permissions.first?.project ?? "Claude Code") needs approval") }
        case .timer:
            if store.state.focus.deadline == nil {
                Text(clockText(store.state.focus.remaining(at: Date()))).monospacedDigit() // paused: nothing to tick
            } else {
                // Only this label ticks each second; nothing else in the notch re-renders for it.
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(clockText(store.state.focus.remaining(at: context.date))).monospacedDigit().contentTransition(.numericText(countsDown: true))
                }
            }
        case .media:
            PlayingWaveform(size: 10, color: Theme.accent, active: media.playing && !reduceMotion)
        case .calendar:
            if let event = nextEvent(at: store.now) {
                Text(countdown(event)).help(event.title)
            }
        case .hud, .notifications: EmptyView()
        case .battery, nil:
            if let level = system.battery {
                HStack(spacing: 4) { Text("\(level)%").monospacedDigit(); Image(systemName: system.charging ? "battery.100percent.bolt" : "battery.100percent") }
            } else { Image(systemName: "square.grid.2x2").foregroundStyle(.secondary) }
        case .device:
            if let level = lastEventBattery?.lowest {
                HStack(spacing: 4) { Text("\(level)%").monospacedDigit(); BatteryGlyph(level: level) }
                    .foregroundStyle(level <= DeviceBattery.lowLevel ? .orange : .primary)
            } else { Text(devices.lastEvent?.connected == true ? "Connected" : "Disconnected").lineLimit(1) }
        }
    }
}
func clockText(_ seconds: Double) -> String { let seconds = seconds.isFinite ? Int(min(86_400_000, max(0, ceil(seconds)))) : 0; return String(format: "%02d:%02d", seconds / 60, seconds % 60) }
func durationText(_ seconds: Double) -> String { let minutes = seconds.isFinite ? Int(min(1_440_000, max(0, seconds / 60))) : 0; return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m" }

/// Empty state with an action, laid out side by side so it fits the 118 pt content band.
struct ConnectState: View {
    var symbol: String
    var title: String
    var detail: String
    var action: String
    var error: String? = nil
    var perform: () -> Void
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: symbol).font(.system(size: 28)).symbolRenderingMode(.hierarchical).foregroundStyle(Theme.accent).frame(width: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(loc(title)).font(.system(size: 13, weight: .semibold))
                Text(loc(detail)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                if let error { Text(error).font(.system(size: 10)).foregroundStyle(.orange).lineLimit(1) }
            }
            Spacer(minLength: 12)
            Button(action: perform) {
                Text(loc(action)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 14).padding(.vertical, 6).background(Theme.accent, in: Capsule())
            }.buttonStyle(.pressable)
        }.padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DashboardView: View {
    @ObservedObject var store: Store
    @State private var hovered: Int?
    var body: some View {
        let widgets = store.state.preferences.dashboardWidgets
        let rows = store.state.preferences.dashboardRows
        HStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { column in
                VStack(spacing: 8) {
                    ForEach(0..<rows, id: \.self) { row in slot(column + row * 4, widgets[column + row * 4]) }
                }
            }
        }.onAppear { store.refreshWeather() }
    }
    private func slot(_ index: Int, _ widget: DashboardWidget) -> some View {
        // Dashboard cells have no titles; the content identifies itself.
        VStack(alignment: .leading, spacing: 6) { content(widget) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, store.state.preferences.dashboardRows == 2 ? 4 : 8)
            .background { tileBackground(widget, hovered: hovered == index) }
            .onHover { inside in hovered = inside ? index : (hovered == index ? nil : hovered) }
            .notchAnimation(.smooth(duration: 0.2), value: hovered)
            .contentShape(Rectangle())
            .help(widget.title)
            .onTapGesture { open(widget) }
            .contextMenu {
                Menu("Replace with") {
                    ForEach(DashboardWidget.allCases) { option in
                        Button { store.state.preferences.setDashboardWidget(option, at: index) } label: { Label(option.title, systemImage: option.symbol) }.disabled(option == widget)
                    }
                }
                Button(store.state.preferences.dashboardRows == 2 ? "Show one row" : "Show two rows") {
                    store.state.preferences.dashboardTwoRows = store.state.preferences.dashboardRows == 1
                }
            }
    }
    /// Each dashboard cell is a soft tile. The date tile carries a wash of the accent; Now Playing takes the artwork's colors.
    @ViewBuilder private func tileBackground(_ widget: DashboardWidget, hovered: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        ZStack {
            shape.fill(hovered ? Color.white.opacity(0.085) : Theme.tile)
            if widget == .summary {
                RadialGradient(colors: [Theme.accent.opacity(0.20), .clear], center: .topLeading, startRadius: 2, endRadius: 150).clipShape(shape)
            }
            if widget == .nowPlaying, store.media.hasTrack { AmbientArtwork(image: store.media.artwork, opacity: 0.30).clipShape(shape) }
            shape.strokeBorder(Theme.hairline, lineWidth: 0.5)
        }
    }
    private func open(_ widget: DashboardWidget) {
        switch widget {
        case .summary: store.select(.dayProgress)
        case .upNext: store.select(.calendar)
        case .todo: store.taskSource = 0; store.select(.todo)
        case .reminders: store.taskSource = 1; store.select(.todo)
        case .dayProgress: store.select(.dayProgress)
        case .nowPlaying: store.select(.media)
        case .weather: store.select(.weather)
        case .system: store.select(.system)
        case .agents: store.select(.agents)
        case .notes: store.select(.notes)
        case .launcher, .pomodoro, .quickToggles, .quote: break
        }
    }
    @ViewBuilder private func content(_ widget: DashboardWidget) -> some View {
        switch widget {
        case .summary: SummaryWidget(store: store, calendar: store.calendar, weather: store.weather)
        case .upNext: AgendaSummary(service: store.calendar)
        case .todo:
            let tasks = store.state.todos.filter { !$0.completed && $0.deletedAt == nil }
            if tasks.isEmpty { Text("All caught up for today").foregroundStyle(.secondary) }
            else { ForEach(tasks.prefix(2)) { task in Text(task.title).lineLimit(1) } }
        case .launcher:
            HStack(spacing: 7) { ForEach(Array(store.state.preferences.launcherItems4.enumerated()), id: \.offset) { _, item in launch(item) } }
        case .notes:
            Button { store.createNote() } label: { Label("Quick capture", systemImage: "plus.circle") }
            Text(store.state.notes.first(where: { $0.deletedAt == nil })?.body.prefix(70) ?? "A little room for your thoughts.").foregroundStyle(.secondary).lineLimit(2)
        case .pomodoro:
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(clockText(store.state.focus.remaining(at: store.now))).font(.system(size: 25, weight: .medium)).monospacedDigit()
                    Text(store.state.focus.phase == .work ? "Time to focus" : "Take a breath").font(.system(size: 9)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button { store.state.focus.toggle(at: store.now) } label: { Image(systemName: store.state.focus.deadline == nil ? "play.circle.fill" : "pause.circle.fill").font(.system(size: 24)).foregroundStyle(.orange) }.help("Start or pause timer")
            }
        case .reminders: ReminderSummary(service: store.calendar)
        case .dayProgress:
            Text(store.now, style: .time).font(.system(size: 19, weight: .medium))
            ProgressView(value: Day.progress(store.now)).tint(.orange)
            Text(loc("%d%% of today", Int(Day.progress(store.now) * 100))).foregroundStyle(.secondary)
        case .quickToggles:
            HStack(spacing: 7) {
                ForEach(store.state.preferences.quickToggleList) { toggle in
                    Button { store.run(toggle) } label: {
                        Image(systemName: toggle.symbol).foregroundStyle(store.isOn(toggle) ? (toggle == .keepAwake ? Color.orange : Theme.accent) : .gray).frame(width: 28, height: 30)
                    }.help(toggle.title).accessibilityLabel(toggle.title)
                }
            }.font(.system(size: 14)).padding(4).background(.white.opacity(0.045), in: Capsule())
        case .quote: QuoteWidget(store: store)
        case .nowPlaying: NowPlayingSummary(service: store.media, store: store)
        case .weather: WeatherSummary(service: store.weather, store: store)
        case .system: SystemSummary(service: store.system)
        case .agents: AgentSummary(service: store.agents)
        }
    }
    private func launch(_ item: LauncherItem) -> some View {
        Button { store.run(item) } label: { LauncherGlyph(item: item) }.help(item.title ?? item.value.components(separatedBy: ".").last ?? item.value)
    }
}
/// A launcher button's icon: the app's own icon, or a symbol for a web address or shortcut.
struct LauncherGlyph: View {
    let item: LauncherItem
    var body: some View {
        switch item.kind {
        case .app:
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.value) { Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 25, height: 25) }
            else { Image(systemName: "app").frame(width: 25, height: 25) }
        case .url: Image(systemName: "safari").font(.system(size: 19)).frame(width: 25, height: 25)
        case .shortcut: Image(systemName: "square.2.layers.3d").font(.system(size: 18)).foregroundStyle(Theme.accent).frame(width: 25, height: 25)
        }
    }
}
/// A short line for the day; click for another.
struct QuoteWidget: View {
    @ObservedObject var store: Store
    @State private var offset = 0
    var body: some View {
        Button { offset += 1 } label: {
            VStack(alignment: .leading, spacing: 3) {
                Image(systemName: "quote.opening").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.accent)
                Text(Quotes.line(on: store.now, offset: offset)).font(.system(size: 12, weight: .medium)).lineLimit(3).multilineTextAlignment(.leading)
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).help("Next line")
    }
}
/// Date, time, weather and today's event count — the first cell of the default dashboard.
struct SummaryWidget: View {
    @Environment(\.notchReduceMotion) private var reduceMotion
    @ObservedObject var store: Store
    @ObservedObject var calendar: CalendarService
    @ObservedObject var weather: WeatherService
    var body: some View {
        let today = calendar.events.filter { Calendar.current.isDateInToday($0.date) }.count
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                Text(store.now.formatted(.dateTime.weekday(.wide)).uppercased()).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.accent)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(store.now.formatted(.dateTime.day())).font(Theme.numerals(24, .bold))
                    Text(store.now.formatted(.dateTime.month(.abbreviated))).font(.system(size: 12, weight: .semibold))
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                Text(store.now, style: .time).font(Theme.numerals(20)).lineLimit(1).minimumScaleFactor(0.7)
                Text(city).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        if let temperature = weather.temperature {
            let unit = weather.displayedFahrenheit ? "°F" : "°C"
            HStack(spacing: 7) {
                Image(systemName: WeatherService.symbol(weather.code, isDay: weather.isDay)).font(.system(size: 16))
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(Int(temperature.rounded()))\(unit) \(WeatherService.condition(weather.code).0)").font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                    if let today = weather.forecast.first {
                        Text("H: \(Int(today.high.rounded()))\(unit) L: \(Int(today.low.rounded()))\(unit)").font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Button { store.refreshWeather(force: true) } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(weather.loading ? 360 : 0))
                        .animation(weather.loading && !reduceMotion ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default, value: weather.loading)
                }.buttonStyle(.pressable).help("Refresh weather")
            }
        }
        HStack(spacing: 4) {
            Text("Today").foregroundStyle(Theme.accent).fontWeight(.semibold)
            Text("·").foregroundStyle(.secondary)
            Text(today == 1 ? loc("1 event") : loc("%d events", today)).foregroundStyle(.secondary)
        }.font(.system(size: 11))
    }
}
extension SummaryWidget {
    /// City only ("Boston"), not the full geocoded "Boston, Massachusetts, United States".
    var city: String {
        guard weather.temperature != nil else { return store.state.preferences.weatherPlace == nil ? "Choose a city" : "" }
        return weather.location.components(separatedBy: ",").first ?? weather.location
    }
}
/// Placeholder artwork: a dark rounded tile lit by a soft spotlight, with a glossy note glyph.
struct ArtworkPlaceholder: View {
    var glyph: CGFloat
    var body: some View {
        ZStack {
            Color(white: 0.11)
            RadialGradient(colors: [.white.opacity(0.42), .white.opacity(0.10), .clear], center: UnitPoint(x: 0.36, y: 0.30), startRadius: 2, endRadius: glyph * 2.2)
            Image(systemName: "music.note").font(.system(size: glyph, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.72)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
        }
    }
}
struct NowPlayingSummary: View {
    @ObservedObject var service: MediaService
    @ObservedObject var store: Store
    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let art = service.artwork { Image(nsImage: art).resizable().scaledToFill() }
                else { ArtworkPlaceholder(glyph: 40) }
            }.frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
            VStack(alignment: .leading, spacing: 4) {
                Text(service.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if service.hasTrack {
                    Text(service.album.isEmpty ? "No album title" : service.album).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                }
                Text(service.artist).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 2)
                HStack(spacing: 16) {
                    transport("previous track", "backward.fill")
                    transport("playpause", service.playing ? "pause.fill" : "play.fill", size: 17)
                    transport("next track", "forward.fill")
                }
            }.padding(.vertical, 6)
        }
    }
    private func transport(_ command: String, _ symbol: String, size: CGFloat = 13) -> some View {
        Button { Task { await service.control(command, app: store.state.preferences.mediaApp) } } label: { Image(systemName: symbol).font(.system(size: size)) }
            .buttonStyle(.pressable).help(command)
    }
}
struct WeatherSummary: View {
    @ObservedObject var service: WeatherService
    @ObservedObject var store: Store
    var body: some View {
        if let temperature = service.temperature {
            HStack(spacing: 8) {
                Image(systemName: WeatherService.condition(service.code).1).symbolRenderingMode(.multicolor).font(.system(size: 22))
                Text("\(Int(temperature.rounded()))°").font(.system(size: 25, weight: .light))
            }
            Text(service.location).foregroundStyle(.secondary).lineLimit(1)
        } else { Text("Choose a city in Weather").foregroundStyle(.secondary) }
    }
}
struct AgentSummary: View {
    @ObservedObject var service: AgentService
    var body: some View {
        if let permission = service.permissions.first {
            HStack(spacing: 6) { StatusDot(status: .waiting); Text("\(permission.project) · \(permission.tool)").lineLimit(1) }
            Text("Needs approval").foregroundStyle(.orange)
        } else if let session = service.sessions.first {
            HStack(spacing: 6) { StatusDot(status: session.status); Text(session.project).lineLimit(1) }
            Text(session.detail).foregroundStyle(.secondary).lineLimit(1)
        } else { Text(service.anyConnected ? "No active sessions" : "Connect a coding agent").foregroundStyle(.secondary) }
    }
}
struct AgendaSummary: View {
    @ObservedObject var service: CalendarService
    var body: some View {
        let upcoming = service.events.filter { $0.end > Date() }
        if upcoming.isEmpty {
            Text(service.calendarGranted ? "No upcoming events" : "Connect your calendar").foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(upcoming.prefix(2))) { event in
                    HStack(spacing: 9) {
                        Image(systemName: "calendar").font(.system(size: 14)).foregroundStyle(Color(nsColor: event.color))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            Text(event.allDay ? "All day" : "\(event.date.formatted(date: .omitted, time: .shortened)) - \(event.end.formatted(date: .omitted, time: .shortened))")
                                .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
            }
        }
    }
}
struct ReminderSummary: View {
    @ObservedObject var service: CalendarService
    var body: some View {
        let tasks = service.reminders.filter { !$0.isCompleted }
        if tasks.isEmpty {
            Text(service.remindersGranted ? "All caught up for today" : "Connect Reminders").foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(tasks.prefix(2)), id: \.calendarItemIdentifier) { reminder in
                    HStack(spacing: 9) {
                        Image(systemName: "checkmark.circle").font(.system(size: 14)).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(reminder.title ?? "Untitled").font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            if let due = reminder.dueDateComponents?.date {
                                Text(due.formatted(.dateTime.month(.abbreviated).day().hour().minute())).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 6)
                        Button { service.complete(reminder) } label: {
                            Image(systemName: "circle").font(.system(size: 20, weight: .light)).foregroundStyle(.white.opacity(0.6))
                        }.buttonStyle(.pressable).help("Mark as done")
                    }
                }
            }
        }
    }
}
struct SystemSummary: View {
    @ObservedObject var service: SystemService
    var body: some View {
        VStack(spacing: 5) {
            HStack { Text("CPU"); Spacer(); Text("\(Int(service.cpu * 100))%") }
            HStack { Text("Memory"); Spacer(); Text("\(Int(service.memory * 100))%") }
        }.monospacedDigit().foregroundStyle(.secondary)
    }
}

/// The see-through layer under the surface in glass mode: real Liquid Glass on macOS 26 and later, a thin
/// material before that.
struct GlassBackdrop: View {
    var body: some View {
        if #available(macOS 26, *) { Color.clear.glassEffect(.clear, in: Rectangle()) }
        else { Rectangle().fill(.ultraThinMaterial) }
    }
}

/// Current conditions next to the dashboard title; click to open the Weather module.
struct HeaderWeather: View {
    @ObservedObject var store: Store
    @ObservedObject var service: WeatherService
    var body: some View {
        if let temperature = service.temperature {
            Button { if store.enabled.contains(.weather) { store.select(.weather) } } label: {
                HStack(spacing: 5) {
                    Image(systemName: WeatherService.symbol(service.code, isDay: service.isDay)).symbolRenderingMode(.multicolor)
                    Text("\(Int(temperature.rounded()))°").monospacedDigit()
                }.font(.system(size: 11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 4).background(.white.opacity(0.1), in: Capsule())
            }.buttonStyle(.pressable).help("\(WeatherService.condition(service.code).0) in \(service.location)")
            .accessibilityLabel("\(Int(temperature.rounded())) degrees, \(WeatherService.condition(service.code).0)")
        }
    }
}

/// "in 20m", "Now" or "12m left" for a calendar event.
func countdownText(_ event: AgendaItem, at now: Date) -> String {
    switch EventCountdown.state(start: event.date, end: event.end, at: now) {
    case .startsIn(let minutes): return loc("in %@", durationText(Double(minutes) * 60))
    case .now: return loc("Now")
    case .left(let minutes): return loc("%@ left", durationText(Double(minutes) * 60))
    }
}

private struct NotchAnimation<Value: Equatable>: ViewModifier {
    @Environment(\.notchReduceMotion) private var reduceMotion
    let animation: Animation
    let value: Value
    func body(content: Content) -> some View { content.animation(reduceMotion ? nil : animation, value: value) }
}
extension View {
    /// `.animation(_:value:)` that stands still when Reduce Motion is on.
    func notchAnimation<Value: Equatable>(_ animation: Animation, value: Value) -> some View { modifier(NotchAnimation(animation: animation, value: value)) }
}
