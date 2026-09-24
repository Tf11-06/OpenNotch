import SwiftUI
import AppKit
import NotchCore
import UniformTypeIdentifiers
import EventKit

struct NotchView: View {
    @ObservedObject var store: Store
    @ObservedObject var presentation: NotchPresentation
    @Namespace private var dockSelection
    private var notchWidth: CGFloat { presentation.notchWidth }
    private var topInset: CGFloat { presentation.topInset }
    private var expandedWidth: CGFloat { presentation.width }
    private var reduceMotion: Bool { store.state.preferences.reducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private var motion: Animation? {
        reduceMotion ? nil : (presentation.open ? .spring(response: NotchLayout.openResponse, dampingFraction: NotchLayout.damping) : .easeInOut(duration: NotchLayout.closeDuration))
    }
    @State private var targeted = false
    var body: some View {
        VStack(spacing: NotchLayout.dockGap) {
            ZStack(alignment: .top) {
                NotchMaterial()
                LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.48), .init(color: .black.opacity(0.48), location: 0.90), .init(color: .white.opacity(0.13), location: 1)], startPoint: .top, endPoint: .bottom)
                VStack(spacing: 0) {
                    header.frame(height: topInset)
                    VStack(spacing: 7) {
                        HStack(spacing: 10) {
                            moduleContent.id(store.selected).transition(.opacity)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: store.selected)
                            VStack(spacing: 13) {
                                ForEach([Module.calendar, .notes, .shelf, .system].filter { store.enabled.contains($0) }) { module in
                                    Button { store.select(module) } label: { Image(systemName: module.symbol).frame(width: 22, height: 22) }
                                        .foregroundStyle(module == store.selected ? .white : .white.opacity(0.35)).help(module.title).accessibilityLabel(module.title)
                                }
                                Spacer(minLength: 0)
                                Button { store.roomy.toggle() } label: { Image(systemName: store.roomy ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right").frame(width: 24, height: 24) }
                                    .help(store.roomy ? "Compact height" : "More room")
                            }.padding(.top, 4)
                        }
                        if let notice = store.notice {
                            HStack(spacing: 6) { Image(systemName: "info.circle"); Text(notice).lineLimit(2); Spacer(); Button { store.notice = nil } label: { Image(systemName: "xmark") } }
                                .font(.system(size: 10)).foregroundStyle(.secondary).padding(.horizontal, 4)
                        }
                    }.padding(.leading, 30).padding(.trailing, 20).padding(.top, 5).padding(.bottom, 20).frame(height: presentation.contentHeight)
                }
                .frame(width: expandedWidth)
                .opacity(presentation.open ? 1 : 0)
                .offset(y: presentation.open ? 0 : -8)
                .animation(reduceMotion ? nil : .easeOut(duration: presentation.open ? 0.18 : 0.08).delay(presentation.open ? 0.07 : 0), value: presentation.open)
                .allowsHitTesting(presentation.open).accessibilityHidden(!presentation.open)
                compactHeader.frame(width: presentation.closedWidth, height: topInset)
                    .opacity(presentation.open ? 0 : 1)
                    .allowsHitTesting(!presentation.open).accessibilityHidden(presentation.open)
            }
            .frame(width: presentation.open ? expandedWidth : presentation.closedWidth,
                   height: presentation.open ? presentation.surfaceHeight : topInset, alignment: .top)
            .clipShape(NotchSilhouette(shoulder: presentation.open ? 16 : 8, lowerRadius: presentation.open ? 40 : 12))
            .overlay {
                NotchSilhouette(shoulder: presentation.open ? 16 : 8, lowerRadius: presentation.open ? 40 : 12)
                    .stroke(LinearGradient(colors: [.clear, .clear, .white.opacity(0.32)], startPoint: .top, endPoint: .bottom), lineWidth: 0.65)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                if targeted { Text("Drop to keep in Shelf").font(.headline).padding().frame(maxWidth: .infinity).background(.blue.opacity(0.85)).clipShape(RoundedRectangle(cornerRadius: 16)) }
            }
            moduleDock.frame(height: NotchLayout.dockHeight)
                .opacity(presentation.open ? 1 : 0).offset(y: presentation.open ? 0 : -16)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18).delay(presentation.open ? 0.10 : 0), value: presentation.open)
                .allowsHitTesting(presentation.open).accessibilityHidden(!presentation.open)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(motion, value: presentation.open)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.92), value: presentation.width)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.92), value: presentation.contentHeight)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
        .font(.system(size: 12))
        .buttonStyle(NotchControlStyle(manualReduceMotion: reduceMotion))
        .contextMenu {
            Button("Settings…") { store.showSettings?() }
            Toggle("Keep open", isOn: $store.pinned)
            Button("Collapse") { store.setExpanded?(false) }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $targeted) { providers in
            for provider in providers {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url: URL?
                    if let data = item as? Data { url = URL(dataRepresentation: data, relativeTo: nil) }
                    else { url = item as? URL }
                    if let url { Task { @MainActor in store.addFiles([url]) } }
                }
            }
            return !providers.isEmpty
        }
        .onChange(of: targeted) { _, value in if value { store.setExpanded?(true) } }
    }
    private var compactHeader: some View {
        HStack(spacing: 0) {
            CompactActivity(store: store, media: store.media).frame(maxWidth: .infinity)
            Color.clear.frame(width: notchWidth + 12)
            CompactStatus(system: store.system).frame(maxWidth: .infinity)
        }.padding(.horizontal, 12).background(.black)
            .contentShape(Rectangle()).onTapGesture { store.setExpanded?(true) }
    }
    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Text(store.selected.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Menu {
                    ForEach(store.state.preferences.profiles) { profile in Button(profile.displayName) { store.applyProfile(profile) } }
                } label: { Text(store.profileName).font(.system(size: 9)).padding(.horizontal, 6).padding(.vertical, 2).background(.white.opacity(0.1), in: Capsule()) }
                .menuStyle(.borderlessButton).fixedSize()
                Spacer(minLength: 0)
            }
            .padding(.leading, 30)
            .frame(width: (expandedWidth - notchWidth - 12) / 2)
            Color.clear.frame(width: notchWidth + 12)
            HStack(spacing: 9) {
                Spacer(minLength: 0)
                Button { store.pinned.toggle() } label: { Image(systemName: store.pinned ? "pin.fill" : "pin").frame(width: 24, height: 24) }.help("Keep open")
                Button { store.showSettings?() } label: { Image(systemName: "gearshape").frame(width: 24, height: 24) }.help("Settings")
                Button { store.setExpanded?(false) } label: { Image(systemName: "chevron.up").frame(width: 24, height: 24) }.help("Collapse · Escape")
            }.foregroundStyle(.secondary).padding(.trailing, 27)
                .frame(width: (expandedWidth - notchWidth - 12) / 2)
        }
    }
    private var moduleDock: some View {
        HStack(spacing: 5) {
            ForEach(store.enabled) { module in
                Button { store.select(module) } label: {
                    Image(systemName: module.symbol).font(.system(size: 13)).frame(width: 30, height: 28)
                        .foregroundStyle(store.selected == module ? .white : .white.opacity(0.5))
                        .background {
                            if store.selected == module { RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.14)).matchedGeometryEffect(id: "selected-module", in: dockSelection) }
                        }
                }.help(module.title).accessibilityLabel(module.title)
            }
        }.padding(.horizontal, 10).padding(.vertical, 3)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.20), lineWidth: 0.5))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: store.selected)
    }
    @ViewBuilder private var moduleContent: some View {
        switch store.selected {
        case .dashboard: DashboardView(store: store)
        case .media: MediaView(service: store.media, store: store)
        case .calendar: AgendaView(service: store.calendar)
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
        case .system: SystemView(service: store.system, preview: store.isPreview)
        case .translation: TranslationView(service: store.translator, store: store)
        case .code: CodeView(service: store.code, store: store)
        }
    }
}
struct NotchMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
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
struct CompactActivity: View {
    @ObservedObject var store: Store
    @ObservedObject var media: MediaService
    var body: some View {
        HStack(spacing: 5) {
            if store.state.focus.deadline != nil {
                Image(systemName: "timer").foregroundStyle(.orange)
                Text(clockText(store.state.focus.remaining(at: store.now))).monospacedDigit()
            } else if store.state.preferences.mediaEnabled && media.playing {
                if let art = media.artwork { Image(nsImage: art).resizable().scaledToFill().frame(width: 19, height: 19).clipShape(RoundedRectangle(cornerRadius: 4)) }
                else { Image(systemName: "music.note").foregroundStyle(.pink) }
                Text(media.title).lineLimit(1)
            } else { Image(systemName: "square.grid.2x2").foregroundStyle(.secondary) }
        }.font(.system(size: 10, weight: .medium))
    }
}
struct CompactStatus: View {
    @ObservedObject var system: SystemService
    var body: some View {
        HStack(spacing: 4) {
            if let battery = system.battery { Text("\(battery)%").monospacedDigit(); Image(systemName: system.charging ? "battery.100percent.bolt" : "battery.100percent") }
            else { Image(systemName: "square.grid.2x2") }
        }.font(.system(size: 10))
    }
}
func clockText(_ seconds: Double) -> String { let seconds = seconds.isFinite ? Int(min(86_400_000, max(0, ceil(seconds)))) : 0; return String(format: "%02d:%02d", seconds / 60, seconds % 60) }
func durationText(_ seconds: Double) -> String { let minutes = seconds.isFinite ? Int(min(1_440_000, max(0, seconds / 60))) : 0; return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m" }

struct Widget<Content: View>: View {
    var title: String
    var symbol: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(title, systemImage: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }.padding(9).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
struct EmptyState: View {
    var symbol: String
    var title: String
    var detail: String
    var body: some View {
        VStack(spacing: 9) { Image(systemName: symbol).font(.system(size: 27)).foregroundStyle(.secondary); Text(title).font(.system(size: 13, weight: .semibold)); Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center) }
            .frame(maxWidth: .infinity, maxHeight: .infinity).padding()
    }
}

struct DashboardView: View {
    @ObservedObject var store: Store
    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 8) {
                Widget(title: "Up next", symbol: "calendar") { AgendaSummary(service: store.calendar) }.onTapGesture { store.select(.calendar) }
                Widget(title: "Todo", symbol: "checklist") {
                    let tasks = store.state.todos.filter { !$0.completed && $0.deletedAt == nil }
                    if tasks.isEmpty { Text("All caught up for today").foregroundStyle(.secondary) }
                    else { ForEach(tasks.prefix(2)) { task in Text(task.title).lineLimit(1) } }
                }.onTapGesture { store.taskSource = 0; store.select(.todo) }
            }
            Divider().opacity(0.5).padding(.vertical, 8)
            VStack(spacing: 8) {
                Widget(title: "Launcher", symbol: "square.grid.2x2") {
                    HStack(spacing: 7) {
                        ForEach(0..<4, id: \.self) { slot in launch(store.state.preferences.launchers[slot], symbol: "app") }
                    }
                }
                Widget(title: "Notes", symbol: "note.text") {
                    Button { store.createNote() } label: { Label("Quick capture", systemImage: "plus.circle") }
                    Text(store.state.notes.first(where: { $0.deletedAt == nil })?.body.prefix(70) ?? "A little room for your thoughts.").foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Divider().opacity(0.5).padding(.vertical, 8)
            VStack(spacing: 8) {
                Widget(title: "Pomodoro", symbol: "timer") {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(clockText(store.state.focus.remaining(at: store.now))).font(.system(size: 25, weight: .medium, design: .rounded)).monospacedDigit()
                            Text(store.state.focus.phase == .work ? "Time to focus" : "Take a breath").font(.system(size: 9)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Button { store.state.focus.toggle(at: store.now) } label: { Image(systemName: store.state.focus.deadline == nil ? "play.circle.fill" : "pause.circle.fill").font(.system(size: 24)).foregroundStyle(.orange) }.help("Start or pause timer")
                    }
                }
                Widget(title: "Reminders", symbol: "checklist") { ReminderSummary(service: store.calendar) }.onTapGesture { store.taskSource = 1; store.select(.todo) }
            }
            Divider().opacity(0.5).padding(.vertical, 8)
            VStack(spacing: 8) {
                Widget(title: "Day Progress", symbol: "sun.horizon") {
                    Text(store.now, style: .time).font(.system(size: 19, weight: .medium, design: .rounded))
                    ProgressView(value: Day.progress(store.now)).tint(.orange)
                    Text("\(Int(Day.progress(store.now) * 100))% of today").foregroundStyle(.secondary)
                }.onTapGesture { store.select(.dayProgress) }
                Widget(title: "Quick toggles", symbol: "switch.2") {
                    HStack(spacing: 7) {
                        Button { store.toggleAwake() } label: { Image(systemName: "cup.and.saucer.fill").foregroundStyle(store.awakeEnabled ? .orange : .gray).frame(width: 28, height: 30) }.help("Keep awake")
                        Button { store.pinned.toggle() } label: { Image(systemName: "pin.fill").foregroundStyle(store.pinned ? .blue : .gray).frame(width: 28, height: 30) }.help("Keep notch open")
                        Button { store.select(.shelf) } label: { Image(systemName: "tray.fill").frame(width: 28, height: 30) }.help("File shelf")
                        Button { store.showSettings?() } label: { Image(systemName: "gearshape").frame(width: 28, height: 30) }.help("Settings")
                    }.font(.system(size: 14)).padding(4).background(.white.opacity(0.045), in: Capsule())
                }
            }
        }.overlay {
            GeometryReader { geometry in
                Rectangle().fill(.white.opacity(0.055)).frame(height: 1).offset(y: geometry.size.height / 2)
            }.allowsHitTesting(false)
        }
    }
    private func launch(_ id: String, symbol: String) -> some View {
        Button {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
            else { store.tell("This app is unavailable. Choose another in Settings → General → Dashboard launcher.") }
        } label: {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 25, height: 25) }
            else { Image(systemName: symbol).frame(width: 25, height: 25) }
        }.help(id.components(separatedBy: ".").last ?? id)
    }
}
struct AgendaSummary: View {
    @ObservedObject var service: CalendarService
    var body: some View {
        if service.events.contains(where: { $0.end > Date() }) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(service.events.filter { $0.end > Date() }.prefix(2))) { event in
                    VStack(alignment: .leading, spacing: 3) { Text(event.title).fontWeight(.medium).lineLimit(1); Text(event.date, style: .time).font(.system(size: 10)).foregroundStyle(.secondary) }
                }
            }
        } else { Text(service.calendarGranted ? "No upcoming events" : "Connect your calendar").foregroundStyle(.secondary) }
    }
}
struct ReminderSummary: View {
    @ObservedObject var service: CalendarService
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let tasks = service.reminders.filter { !$0.isCompleted }
            if tasks.isEmpty {
                Text(service.remindersGranted ? "All caught up for today" : "Connect Reminders").foregroundStyle(.secondary)
            } else {
                ForEach(Array(tasks.prefix(2)), id: \.calendarItemIdentifier) { reminder in
                    Text(reminder.title ?? "Untitled").lineLimit(1)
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
