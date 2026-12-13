import SwiftUI
import AppKit
import NotchCore
import EventKit
import UniformTypeIdentifiers
import AVKit

struct MediaView: View {
    @ObservedObject var service: MediaService
    @ObservedObject var store: Store
    @State private var scrubPosition: Double?
    @State private var scrubTrack = ""
    private var compact: Bool { store.mediaCompact }
    private var app: String { store.state.preferences.mediaApp }
    private var lyrics: LyricsService { store.lyrics }
    var body: some View {
        player.background(alignment: .center) { ambient }
    }
    /// The music tints the player: a soft wash of the artwork's colors that fades out toward the bottom.
    private var ambient: some View {
        AmbientArtwork(image: service.artwork, opacity: 0.32)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.28), .init(color: .black.opacity(0.4), location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .padding(.horizontal, -28).padding(.top, -40).padding(.bottom, -12)
            .allowsHitTesting(false)
    }
    @ViewBuilder private var player: some View {
        if !store.state.preferences.mediaEnabled {
            ConnectState(symbol: "music.note", title: "Media is off", detail: "Turn it on in Settings to show what is playing on your Mac.", action: "Open Settings") { store.showSettings?() }
        } else if compact {
            HStack(spacing: 16) {
                artwork(size: 84, radius: 18)
                VStack(alignment: .leading, spacing: 3) {
                    Text(service.title).font(.system(size: 15, weight: .bold)).lineLimit(1)
                    Text(service.artist).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
                    timeline
                }
                transportRow(spacing: 18, main: 24, side: 16, extras: false)
            }
        } else {
            ZStack(alignment: .bottom) {
                // Spectrum runs the full width, under the artwork and the controls.
                Group {
                    switch store.state.preferences.mediaVisualizer ?? "bars" {
                    case "off": EmptyView()
                    case "wave": SpectrumWave(active: service.playing && store.isExpanded).frame(height: 56).opacity(0.55)
                    default: SpectrumBars(active: service.playing && store.isExpanded).frame(height: 56).opacity(0.38)
                    }
                }.allowsHitTesting(false)
                    .padding(.bottom, 2)
                HStack(alignment: .top, spacing: 24) {
                    artwork(size: 138, radius: 28).padding(.top, 26)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(service.title).font(.system(size: 24, weight: .bold)).lineLimit(1)
                        Text(service.artist).font(.system(size: 15, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
                        if showLyrics { lyricsBlock } else { Spacer(minLength: 10) }
                        timeline
                        transportRow(spacing: 26, main: 24, side: 20, extras: true).padding(.top, 2).frame(maxWidth: .infinity, alignment: .center)
                        if let error = service.error { Text(error).font(.system(size: 10)).foregroundStyle(.orange).lineLimit(1) }
                    }.padding(.top, 8).padding(.bottom, 10)
                }
            }
        }
    }
    private func artwork(size: CGFloat, radius: CGFloat) -> some View {
        Group {
            if let art = service.artwork { Image(nsImage: art).resizable().scaledToFill() }
            else { ArtworkPlaceholder(glyph: size * 0.42) }
        }.frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
    }
    private var showLyrics: Bool { (store.state.preferences.showLyrics ?? false) && service.hasTrack }
    /// The line being sung and the next one, following playback; empty gaps and songs without lyrics leave the space quiet.
    private var lyricsBlock: some View {
        let window = Lyrics.window(in: lyrics.lines, at: service.elapsed(at: store.now))
        return VStack(alignment: .leading, spacing: 3) {
            if !window.current.isEmpty { Text(window.current).font(.system(size: 17, weight: .semibold)).lineLimit(1).id(window.current).transition(.opacity) }
            if let next = window.next { Text(next).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary).lineLimit(1) }
            if lyrics.phase == .none { Text("No synced lyrics for this song").font(.system(size: 12)).foregroundStyle(.tertiary) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .notchAnimation(.easeOut(duration: 0.2), value: window.current)
        .task(id: "\(service.title)|\(service.artist)|\(Int(service.duration))") {
            await lyrics.load(title: service.title, artist: service.artist, album: service.album, duration: service.duration)
        }
    }
    private var timeline: some View {
        VStack(spacing: 2) {
            ScrubBar(value: scrubPosition ?? service.elapsed(at: store.now), total: service.duration) { position, done in
                if scrubPosition == nil { scrubTrack = service.title + service.artist }
                scrubPosition = position
                if done {
                    if scrubTrack == service.title + service.artist { Task { await service.seek(to: position, app: app) } }
                    scrubPosition = nil
                }
            }.disabled(service.duration <= 0 || service.controlling)
            HStack { Text(mediaTime(scrubPosition ?? service.elapsed(at: store.now))).contentTransition(.numericText()); Spacer(); Text(mediaTime(service.duration)) }
                .font(Theme.numerals(11, .medium)).foregroundStyle(.secondary)
                .notchAnimation(.smooth(duration: 0.25), value: mediaTime(scrubPosition ?? service.elapsed(at: store.now)))
        }
    }
    private func transportRow(spacing: CGFloat, main: CGFloat, side: CGFloat, extras: Bool) -> some View {
        let row = HStack(spacing: spacing) {
            if extras { toggle("shuffle", "shuffle", on: service.shuffleOn, size: side * 0.85, help: "Shuffle") }
            transport("previous track", "backward.fill", size: side)
            playButton(size: main)
            transport("next track", "forward.fill", size: side)
            if extras {
                toggle("repeat", service.repeatMode == 2 ? "repeat.1" : "repeat", on: service.repeatMode > 1, size: side * 0.85, help: "Repeat")
                AirPlayButton().frame(width: side * 1.3, height: side * 1.3).help("AirPlay")
            }
        }
        return Group {
            if extras {
                row.padding(.horizontal, 18).padding(.vertical, 5).background(Color(white: 0.12).opacity(0.94), in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 0.5))
            } else { row }
        }
    }
    /// Play and pause sit in an accent disc, the one bright control on the player.
    private func playButton(size: CGFloat) -> some View {
        Button { Task { await service.control("playpause", app: app) } } label: {
            Image(systemName: service.playing ? "pause.fill" : "play.fill").font(.system(size: size * 0.62, weight: .bold))
                .foregroundStyle(Theme.onAccent).contentTransition(.symbolEffect(.replace))
                .frame(width: size * 1.5, height: size * 1.5).background(Theme.accent, in: Circle())
        }.buttonStyle(.pressable).help("Play/Pause").disabled(service.controlling)
    }
    private func transport(_ command: String, _ symbol: String, size: CGFloat) -> some View {
        Button { Task { await service.control(command, app: app) } } label: { Image(systemName: symbol).font(.system(size: size)).contentTransition(.symbolEffect(.replace)) }
            .buttonStyle(.pressable).help(command.capitalized).disabled(service.controlling)
    }
    private func toggle(_ command: String, _ symbol: String, on: Bool, size: CGFloat, help: String) -> some View {
        Button { Task { await service.control(command, app: app) } } label: {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold)).foregroundStyle(on ? Color.white : Color.white.opacity(0.55))
        }.buttonStyle(.pressable).help(help).disabled(service.controlling || !service.hasTrack)
    }
}

/// "m:ss" (or "h:mm:ss") as in the media timeline.
func mediaTime(_ seconds: Double) -> String {
    let total = seconds.isFinite ? Int(max(0, seconds)) : 0
    return total >= 3600 ? String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60) : String(format: "%d:%02d", total / 60, total % 60)
}

/// The system AirPlay route picker, styled to sit with the transport buttons.
struct AirPlayButton: NSViewRepresentable {
    func makeNSView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.isRoutePickerButtonBordered = false
        view.setRoutePickerButtonColor(.white.withAlphaComponent(0.7), for: .normal)
        view.setRoutePickerButtonColor(.white, for: .active)
        return view
    }
    func updateNSView(_ view: AVRoutePickerView, context: Context) {}
}

/// Thin full-width progress line with a draggable position, as in the media timeline.
struct ScrubBar: View {
    var value: Double
    var total: Double
    var onChange: (Double, Bool) -> Void
    @State private var hovering = false
    var body: some View {
        GeometryReader { geometry in
            let fraction = total > 0 ? min(1, max(0, value / total)) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.16))
                Capsule().fill(Theme.accent).frame(width: geometry.size.width * fraction)
            }
            .frame(height: hovering ? 7 : 5).frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { onChange(total * min(1, max(0, $0.location.x / geometry.size.width)), false) }
                .onEnded { onChange(total * min(1, max(0, $0.location.x / geometry.size.width)), true) })
            .onHover { hovering = $0 }
            .notchAnimation(.easeOut(duration: 0.12), value: hovering)
        }.frame(height: 14).accessibilityLabel("Playback position")
    }
}

/// Decorative waveform alternative to the bars, same 12 fps budget and pause rules.
struct SpectrumWave: View {
    var active: Bool
    @Environment(\.notchReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !active || reduceMotion)) { context in
            let t = active && !reduceMotion ? context.date.timeIntervalSinceReferenceDate : 0
            Canvas { graphics, size in
                for (layer, color) in [(0, Theme.accent), (1, Theme.accent.opacity(0.55))] {
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: size.height))
                    for step in 0...80 {
                        let x = size.width * Double(step) / 80
                        let phase = Double(step) / 80 * .pi * 6 + t * (2.2 + Double(layer)) + Double(layer)
                        let amplitude = 0.35 + 0.25 * sin(Double(step) / 13 + t * 0.7)
                        path.addLine(to: CGPoint(x: x, y: size.height * (0.55 - amplitude * 0.45 * sin(phase))))
                    }
                    path.addLine(to: CGPoint(x: size.width, y: size.height)); path.closeSubpath()
                    graphics.fill(path, with: .color(color.opacity(0.55)))
                }
            }
        }
    }
}

/// Decorative spectrum bars. Animates at 12 fps only while music plays and the notch is open.
struct SpectrumBars: View {
    var active: Bool
    @Environment(\.notchReduceMotion) private var reduceMotion
    private let count = 28
    /// Shades of the chosen accent, so the visualizer follows the palette setting.
    private let palette: [Color] = [Theme.accent, Theme.accent.opacity(0.6), Theme.accent.opacity(0.8)]
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !active || reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            GeometryReader { geometry in
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(0..<count, id: \.self) { index in
                        let rest = 0.16 + 0.18 * (sin(Double(index) * 1.3) + 1) / 2
                        let wave = active && !reduceMotion ? (sin(t * 3.1 + Double(index) * 0.9) + sin(t * 5.3 + Double(index) * 1.7)) / 4 + 0.5 : rest
                        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette[index % palette.count].opacity(0.55 + 0.35 * wave))
                            .frame(maxWidth: .infinity).frame(height: max(14, geometry.size.height * wave))
                    }
                }.frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }
}

struct AgendaView: View {
    @ObservedObject var service: CalendarService
    @ObservedObject var store: Store
    @Namespace private var daySelection
    private var day: Date { store.calendarDay }
    private var week: [Date] {
        var calendar = Calendar.current
        calendar.firstWeekday = 2 // Monday-first week strip,
        let start = calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? day
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }
    var body: some View {
        content.onAppear {
            // Always opens on today, even if an earlier visit browsed to another day or month.
            let today = Calendar.current.startOfDay(for: Date())
            if store.calendarDay != today { store.calendarDay = today } else { service.browse(around: today) }
        }
    }
    @ViewBuilder private var content: some View {
        if !service.calendarGranted {
            ConnectState(symbol: "calendar", title: "Calendar isn't connected", detail: service.message, action: "Connect Calendar") {
                Task { await service.requestCalendar() }
            }
        } else if store.calendarListMode || !query.isEmpty {
            eventList.frame(maxWidth: .infinity)
        } else {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: -2) {
                    Text(day.formatted(.dateTime.weekday(.wide)).uppercased()).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.accent).lineLimit(1).minimumScaleFactor(0.7)
                    Text(day.formatted(.dateTime.day())).font(Theme.numerals(46, .bold))
                    Text(day.formatted(.dateTime.month(.abbreviated).year())).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                }.frame(width: 84, alignment: .leading)
                if store.calendarMonthMode { monthGrid } else {
                    HStack(spacing: 4) { ForEach(week, id: \.self) { dayCell($0) } }
                        .notchAnimation(.snappy(duration: 0.3), value: store.calendarDay)
                        .gesture(DragGesture(minimumDistance: 20).onEnded { value in shiftWeek(value.translation.width < 0 ? 1 : -1) })
                }
                eventList.frame(maxWidth: .infinity)
            }
        }
    }
    /// Compact Monday-first month grid (month view); tap a day to list its events.
    private var monthGrid: some View {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let month = calendar.dateInterval(of: .month, for: day) ?? DateInterval(start: day, duration: 86_400 * 30)
        let gridStart = calendar.dateInterval(of: .weekOfYear, for: month.start)?.start ?? month.start
        let days = (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: gridStart) }
        let weeks = Int((Double(calendar.dateComponents([.day], from: gridStart, to: month.end).day ?? 35) / 7).rounded(.up))
        return VStack(spacing: 1) {
            HStack(spacing: 0) {
                ForEach(["M", "T", "W", "T", "F", "S", "S"].indices, id: \.self) { index in
                    Text(["M", "T", "W", "T", "F", "S", "S"][index]).font(.system(size: 8, weight: .bold)).foregroundStyle(index >= 5 ? .orange : .secondary).frame(width: 26)
                }
            }
            ForEach(0..<weeks, id: \.self) { week in
                HStack(spacing: 0) {
                    ForEach(days[(week * 7)..<(week * 7 + 7)], id: \.self) { date in
                        let inMonth = calendar.isDate(date, equalTo: day, toGranularity: .month)
                        let today = calendar.isDateInToday(date), selected = calendar.isDate(date, inSameDayAs: day)
                        let hasEvents = service.shown.contains { calendar.isDate($0.date, inSameDayAs: date) }
                        Button { store.calendarDay = calendar.startOfDay(for: date) } label: {
                            Text(date.formatted(.dateTime.day())).font(.system(size: 10, weight: today || selected ? .bold : .medium)).monospacedDigit()
                                .foregroundStyle(today ? Theme.onAccent : (inMonth ? .white.opacity(0.85) : .white.opacity(0.3)))
                                .frame(width: 22, height: 13)
                                .background(today ? AnyShapeStyle(Theme.accent) : (selected ? AnyShapeStyle(.white.opacity(0.15)) : AnyShapeStyle(.clear)), in: Capsule())
                                .overlay(alignment: .bottom) { if hasEvents && !today { Circle().fill(Theme.accent).frame(width: 3, height: 3).offset(y: 3) } }
                                .frame(width: 26)
                        }.buttonStyle(.pressable)
                    }
                }
            }
        }.gesture(DragGesture(minimumDistance: 20).onEnded { value in
            store.calendarDay = Calendar.current.date(byAdding: .month, value: value.translation.width < 0 ? 1 : -1, to: day) ?? day
        })
    }
    private func dayCell(_ date: Date) -> some View {
        let calendar = Calendar.current
        let today = calendar.isDateInToday(date), selected = calendar.isDate(date, inSameDayAs: day)
        let weekend = calendar.isDateInWeekend(date)
        let hasEvents = service.shown.contains { calendar.isDate($0.date, inSameDayAs: date) }
        return Button { store.calendarDay = calendar.startOfDay(for: date) } label: {
            VStack(spacing: 5) {
                Text(date.formatted(.dateTime.weekday(.abbreviated)).uppercased()).font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(today ? Theme.accent : (weekend ? .orange.opacity(0.85) : .secondary))
                Text(date.formatted(.dateTime.day())).font(Theme.numerals(16, today || selected ? .bold : .medium))
                    .foregroundStyle(today ? Theme.onAccent : .white)
                    .frame(width: 34, height: 34)
                    .background {
                        if today { Circle().fill(Theme.accent) }
                        else if selected { Circle().fill(.white.opacity(0.16)).matchedGeometryEffect(id: "day-selection", in: daySelection) }
                    }
                    .overlay(Circle().strokeBorder(selected && today ? .white.opacity(0.7) : .clear, lineWidth: 1.5).padding(-3))
                Circle().fill(hasEvents ? Theme.accent : .clear).frame(width: 4, height: 4)
            }.frame(width: 40, height: 76, alignment: .center)
        }.buttonStyle(.pressable)
    }
    private var query: String { store.searching ? store.searchQuery.trimmingCharacters(in: .whitespaces) : "" }
    /// Selected day normally; every upcoming event in list mode; matching events while searching.
    private var listing: [AgendaItem] {
        if !query.isEmpty { return service.shown.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.detail.localizedCaseInsensitiveContains(query) } }
        if store.calendarListMode { return service.events.filter { $0.end > store.now } }
        return service.shown.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
    }
    private var showsDates: Bool { store.calendarListMode || !query.isEmpty }
    @ViewBuilder private var eventList: some View {
        let items = listing
        if items.isEmpty {
            Text(!query.isEmpty ? loc("No events match “%@”", query) : store.calendarListMode ? "Nothing coming up" : Calendar.current.isDateInToday(day) ? "Nothing else today" : "No events")
                .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 6) {
                    let upNext = Calendar.current.isDateInToday(day) && !showsDates ? items.first(where: { !$0.allDay && $0.end > store.now })?.id : nil
                    ForEach(items) { event in
                        let highlighted = event.id == upNext
                        HStack(alignment: .top, spacing: 10) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(Color(nsColor: event.color)).frame(width: 3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.allDay ? "All day" : event.date.formatted(date: .omitted, time: .shortened)).foregroundStyle(Theme.accent).fontWeight(.bold)
                                    .lineLimit(1).truncationMode(.tail)
                                if showsDates { Text(event.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).foregroundStyle(.secondary).lineLimit(1) }
                                else if !event.allDay { Text(event.end.formatted(date: .omitted, time: .shortened)).foregroundStyle(.secondary).lineLimit(1) }
                            }.font(.system(size: 12)).frame(width: showsDates ? 84 : 56, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                if !event.detail.isEmpty { Label(event.detail, systemImage: "mappin").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
                            }
                            Spacer(minLength: 4)
                            if highlighted {
                                Text(countdownText(event, at: store.now)).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.onAccent).contentTransition(.numericText()).notchAnimation(.smooth, value: countdownText(event, at: store.now))
                                    .padding(.horizontal, 8).padding(.vertical, 3).background(Theme.accent, in: Capsule())
                            }
                            if let url = event.url, ["https", "http"].contains(url.scheme ?? "") {
                                Button("Join") { NSWorkspace.shared.open(url) }.buttonStyle(.borderedProminent).controlSize(.small)
                            }
                        }.padding(.horizontal, 10).padding(.vertical, 6).fixedSize(horizontal: false, vertical: true)
                            .themeTile(fill: highlighted ? Theme.accent.opacity(0.14) : Theme.tile)
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    }
                }.notchAnimation(.smooth(duration: 0.28), value: items.map(\.id))
            }
        }
    }
    private func shiftWeek(_ direction: Int) { store.shiftCalendar(days: 7 * direction) }
}

struct TodoView: View {
    @Environment(\.notchReduceMotion) private var reduceMotion
    @ObservedObject var store: Store
    @ObservedObject var calendar: CalendarService
    private var source: Int { store.taskSource }
    @State private var filter = 1 // 0 all, 1 active, 2 done
    @State private var dateFilter = TaskDateFilter.all
    @State private var adding = false
    @State private var editing: UUID?
    @State private var renameDraft = ""
    @State private var dating: UUID?
    @State private var dateDraft = Date()
    @State private var dragging: UUID?
    @FocusState private var fieldFocused: Bool
    @FocusState private var renameFocused: Bool
    private var compact: Bool { store.state.preferences.todoCompact ?? false }
    private var manualOrder: Bool { store.state.preferences.todoManualOrder ?? false }
    private var liveTodos: [Todo] { store.state.todos.filter { $0.deletedAt == nil } }
    /// Local tasks after the All / Active / Done filter, before the date chip.
    private var statusTodos: [Todo] {
        if source == 2 { return store.state.todos.filter { $0.deletedAt != nil } }
        return liveTodos.filter { filter == 0 || (filter == 1 ? !$0.completed : $0.completed) }
    }
    private var statusReminders: [EKReminder] {
        calendar.reminders.filter { filter == 0 || (filter == 1 ? !$0.isCompleted : $0.isCompleted) }
            .filter { store.reminderListID.isEmpty || $0.calendar.calendarIdentifier == store.reminderListID }
    }
    private var query: String { store.searching ? store.searchQuery.trimmingCharacters(in: .whitespaces) : "" }
    private var localRows: [Todo] {
        let rows = statusTodos.filter { dateFilter.matches(due: $0.due, done: $0.completed, now: store.now) }
            .filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }
        return manualOrder ? rows : rows.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }
    private var reminderRows: [EKReminder] {
        statusReminders.filter { dateFilter.matches(due: $0.dueDateComponents?.date, done: $0.isCompleted, now: store.now) }
            .filter { query.isEmpty || ($0.title ?? "").localizedCaseInsensitiveContains(query) }
            .sorted { ($0.dueDateComponents?.date ?? .distantFuture) < ($1.dueDateComponents?.date ?? .distantFuture) }
    }
    private func count(_ chip: TaskDateFilter) -> Int {
        source == 1 ? statusReminders.filter { chip.matches(due: $0.dueDateComponents?.date, done: $0.isCompleted, now: store.now) }.count
                    : statusTodos.filter { chip.matches(due: $0.due, done: $0.completed, now: store.now) }.count
    }
    private var showField: Bool { source != 2 && (adding || (source == 0 ? localRows.isEmpty : reminderRows.isEmpty && calendar.remindersGranted)) }
    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                filterRow(0, "All", "tray.fill", source == 1 ? calendar.reminders.count : liveTodos.count)
                filterRow(1, "Active", "circle", source == 1 ? calendar.reminders.filter { !$0.isCompleted }.count : liveTodos.filter { !$0.completed }.count)
                filterRow(2, "Done", "checkmark.circle", source == 1 ? calendar.reminders.filter(\.isCompleted).count : liveTodos.filter(\.completed).count)
                if source != 1 {
                    let trashed = store.state.todos.filter { $0.deletedAt != nil }.count
                    Button { store.taskSource = source == 2 ? 0 : 2 } label: { filterLabel("Trash", "trash", trashed, selected: source == 2) }
                        .buttonStyle(.pressable).help("Deleted tasks, kept for 30 days")
                }
            }.frame(width: 126).padding(6).frame(maxHeight: .infinity, alignment: .top).themeTile(radius: 16)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(TaskDateFilter.allCases) { chip($0) }
                    if source == 2 { Text("Trash").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 6) }
                }
                if showField {
                    HStack(spacing: 8) {
                        TextField(source == 1 ? "New reminder" : (dateFilter == .day ? "Add a task for today" : "Add a task"), text: $store.taskDraft)
                            .textFieldStyle(.plain).focused($fieldFocused).onSubmit(add)
                            .onExitCommand { adding = false; store.taskDraft = "" }
                        if adding { Button("Cancel") { adding = false; store.taskDraft = "" }.buttonStyle(.pressable).font(.system(size: 11)).foregroundStyle(.secondary) }
                    }.padding(.horizontal, 10).padding(.vertical, 5).background(.white.opacity(0.08), in: Capsule())
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 2) {
                        if source == 1 { reminderList } else { localList }
                    }.notchAnimation(.snappy(duration: 0.25), value: localRows.map(\.id))
                }
            }.frame(maxWidth: .infinity, alignment: .leading).notchAnimation(.easeOut(duration: 0.15), value: showField)
        }.onChange(of: store.taskFieldRequest) { _, _ in adding = true; DispatchQueue.main.async { fieldFocused = true } }
    }
    private func filterRow(_ tag: Int, _ title: String, _ symbol: String, _ count: Int) -> some View {
        Button { filter = tag; if source == 2 { store.taskSource = 0 } } label: { filterLabel(title, symbol, count, selected: filter == tag && source != 2) }
            .buttonStyle(.pressable)
    }
    private func filterLabel(_ title: String, _ symbol: String, _ count: Int, selected: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(selected ? Theme.accent : .white.opacity(0.5)).frame(width: 18)
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(selected ? .white : .white.opacity(0.55))
            Spacer(minLength: 0)
            Text("\(count)").font(Theme.numerals(11, .medium)).foregroundStyle(.secondary)
        }.padding(.horizontal, 8).padding(.vertical, 4)
            .background(selected ? AnyShapeStyle(.white.opacity(0.10)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
    }
    private func chip(_ option: TaskDateFilter) -> some View {
        let selected = dateFilter == option, total = count(option)
        return Button { dateFilter = option } label: {
            HStack(spacing: 4) {
                Text(option.title)
                if total > 0 { Text("\(total)").foregroundStyle(selected ? Theme.onAccent.opacity(0.6) : .secondary) }
            }
            .font(.system(size: 11, weight: .semibold)).padding(.horizontal, 9).padding(.vertical, 3)
            .foregroundStyle(selected ? Theme.onAccent : .white)
            .background(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.white.opacity(0.1)), in: Capsule())
        }.buttonStyle(.pressable)
    }
    @ViewBuilder private var localList: some View {
        if localRows.isEmpty && !showField {
            Text(source == 2 ? "Trash is empty" : (filter == 2 ? "Nothing finished yet" : "All clear")).foregroundStyle(.secondary).padding(.top, 18)
        }
        ForEach(localRows) { task in
            TaskRow(done: task.completed, due: task.due, now: store.now, compact: compact, canToggle: source != 2,
                    toggle: { update(task) { $0.completed.toggle(); $0.completedAt = $0.completed ? Date() : nil } },
                    reorderable: source == 0) {
                if editing == task.id {
                    TextField("Task", text: $renameDraft).textFieldStyle(.plain).font(.system(size: 13, weight: .semibold))
                        .focused($renameFocused).onSubmit { rename(task) }.onExitCommand { editing = nil }
                        .padding(.horizontal, 8).padding(.vertical, 3).background(.white.opacity(0.1), in: Capsule())
                        .onAppear { DispatchQueue.main.async { renameFocused = true } }
                        .onChange(of: renameFocused) { _, focused in if !focused && editing == task.id { rename(task) } }
                } else {
                    Text(task.title).font(.system(size: 13, weight: .semibold)).strikethrough(task.completed).foregroundStyle(task.completed ? .secondary : .primary).lineLimit(1)
                    if let deletedAt = task.deletedAt { Text(Self.purgeLabel(deletedAt, now: store.now)).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary).lineLimit(1) }
                }
            } actions: {
                if source == 2 {
                    RowButton(symbol: "arrow.uturn.backward", help: "Restore") { update(task) { $0.deletedAt = nil } }
                } else {
                    RowButton(symbol: "pencil", help: "Rename") { renameDraft = task.title; editing = task.id }
                    RowButton(symbol: "trash", help: "Move to trash") { update(task) { $0.deletedAt = Date() } }
                }
            }
            .onDrag {
                guard source == 0 else { return NSItemProvider() }   // no reordering in Trash
                dragging = task.id
                return NSItemProvider(object: task.id.uuidString as NSString)
            }
            .onDrop(of: [.text], delegate: TodoDropDelegate(enabled: source == 0, task: task.id, dragging: $dragging, move: move))
            .opacity(dragging == task.id ? 0.4 : 1)
            .scaleEffect(dragging == task.id ? 0.98 : 1)
            .notchAnimation(.smooth(duration: 0.2), value: dragging)
            // Hover doesn't fire during a drag session, so any later hover means it was cancelled or dropped outside a row.
            .onHover { _ in if dragging != nil && NSEvent.pressedMouseButtons == 0 { dragging = nil } }
            .transition(.opacity)
            .contextMenu {
                Button("Due today") { update(task) { $0.due = Self.endOfDay(store.now) } }
                Button("Due tomorrow") { update(task) { $0.due = Self.endOfDay(store.now.addingTimeInterval(86_400)) } }
                Button("Due next week") { update(task) { $0.due = Self.endOfDay(store.now.addingTimeInterval(7 * 86_400)) } }
                Button("Choose date…") { dateDraft = task.due ?? Self.endOfDay(store.now.addingTimeInterval(86_400)); dating = task.id }
                Divider()
                Button("No due date") { update(task) { $0.due = nil } }.disabled(task.due == nil)
            }
            .popover(isPresented: Binding(get: { dating == task.id }, set: { if !$0 { dating = nil } }), arrowEdge: .bottom) {
                datePopover(task)
            }
        }
    }
    @ViewBuilder private var reminderList: some View {
        if !calendar.remindersGranted {
            HStack(spacing: 12) {
                Text("Connect Reminders to see your lists here.").foregroundStyle(.secondary)
                Button { Task { await calendar.requestReminders() } } label: {
                    Text("Connect").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.onAccent).padding(.horizontal, 12).padding(.vertical, 4).background(Theme.accent, in: Capsule())
                }.buttonStyle(.pressable)
            }.padding(.top, 14)
        } else if reminderRows.isEmpty && !showField {
            Text("No reminders here").foregroundStyle(.secondary).padding(.top, 18)
        }
        ForEach(reminderRows, id: \.calendarItemIdentifier) { reminder in
            TaskRow(done: reminder.isCompleted, due: reminder.dueDateComponents?.date, now: store.now, compact: compact,
                    canToggle: reminder.calendar.allowsContentModifications, toggle: { calendar.complete(reminder) }) {
                Text(reminder.title ?? "Untitled").font(.system(size: 13, weight: .semibold)).strikethrough(reminder.isCompleted).lineLimit(1)
            } actions: { EmptyView() }
        }
    }
    /// Calendar picker opened from a task's "Choose date…" menu item.
    private func datePopover(_ task: Todo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(task.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            DatePicker("Due", selection: $dateDraft, displayedComponents: .date).datePickerStyle(.graphical).labelsHidden()
            HStack {
                Spacer()
                Button("Cancel") { dating = nil }.keyboardShortcut(.cancelAction)
                Button("Set date") { update(task) { $0.due = Self.endOfDay(dateDraft) }; dating = nil }.keyboardShortcut(.defaultAction)
            }
        }.padding(12).frame(width: 240)
    }
    static func endOfDay(_ date: Date) -> Date {
        Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: date) ?? date
    }
    private func add() {
        let value = store.taskDraft.trimmingCharacters(in: .whitespacesAndNewlines); guard !value.isEmpty else { return }
        let dayDue: Date? = dateFilter == .day ? Self.endOfDay(store.now) : nil
        if source == 1 {
            guard calendar.addReminder(value, listID: store.reminderListID, dueDate: dayDue) else { store.tell(calendar.message); return }
        } else { store.addTodo(value, due: dayDue) }
        store.taskDraft = ""; adding = false
    }
    private func rename(_ todo: Todo) {
        let value = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.isEmpty { update(todo) { $0.title = value } }
        editing = nil
    }
    /// How long a trashed task has before it's deleted for good.
    private static func purgeLabel(_ deletedAt: Date, now: Date) -> String {
        switch TrashRetention.daysLeft(deletedAt: deletedAt, now: now) {
        case 0: return loc("Deletes today")
        case 1: return loc("Deletes in 1 day")
        case let days: return loc("Deletes in %d days", days)
        }
    }
    /// Live reorder while a task is dragged over another one; the first drag switches from due-date order to your own.
    private func move(_ moving: UUID, onto target: UUID) {
        let visible = localRows.map(\.id)
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
            if !manualOrder {
                store.state.todos = TodoOrder.adopt(store.state.todos, visibleOrder: visible)
                store.state.preferences.todoManualOrder = true
            }
            store.state.todos = TodoOrder.reorder(store.state.todos, visible: visible, moving: moving, onto: target)
        }
    }
    private func update(_ todo: Todo, _ mutation: (inout Todo) -> Void) {
        if let index = store.state.todos.firstIndex(where: { $0.id == todo.id }) { mutation(&store.state.todos[index]) }
    }
}

/// Drop target on each local task row: hovering a dragged task over another one moves it there right away.
private struct TodoDropDelegate: DropDelegate {
    let enabled: Bool
    let task: UUID
    @Binding var dragging: UUID?
    let move: (UUID, UUID) -> Void
    func validateDrop(info: DropInfo) -> Bool { enabled && dragging != nil }
    func dropEntered(info: DropInfo) {
        guard enabled, let dragged = dragging, dragged != task else { return }
        move(dragged, task)
    }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: enabled ? .move : .forbidden) }
    func performDrop(info: DropInfo) -> Bool { dragging = nil; return enabled }
}

/// One task: an Apple Reminders-style completion circle, the title, its due time on the right and quiet actions.
struct TaskRow<Title: View, Actions: View>: View {
    let done: Bool
    let due: Date?
    let now: Date
    let compact: Bool
    let canToggle: Bool
    let toggle: () -> Void
    var reorderable = false
    @ViewBuilder let title: () -> Title
    @ViewBuilder let actions: () -> Actions
    @State private var hovering = false
    private var overdue: Bool { !done && (due.map { $0 < now } ?? false) }
    private var dueText: String {
        guard let due else { return "" }
        return Calendar.current.isDate(due, inSameDayAs: now) ? due.formatted(date: .omitted, time: .shortened) : due.formatted(.dateTime.month(.abbreviated).day())
    }
    var body: some View {
        HStack(spacing: 10) {
            if reorderable {
                Image(systemName: "line.3.horizontal").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                    .opacity(hovering ? 1 : 0.35).frame(width: 10).help(loc("Drag to reorder")).accessibilityHidden(true)
            }
            Button(action: toggle) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 20, weight: .light))
                    .foregroundStyle(done ? Theme.accent : (overdue ? Color.orange : .white.opacity(0.55)))
                    .contentTransition(.symbolEffect(.replace))
            }.buttonStyle(.pressable).disabled(!canToggle).help(loc("Complete")).accessibilityLabel(loc("Complete"))
            title()
            Spacer(minLength: 4)
            actions().opacity(hovering ? 1 : 0.5)
            if due != nil {
                Text(dueText).font(.system(size: 11, weight: .medium)).foregroundStyle(overdue ? Color.orange : Color.secondary).lineLimit(1)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, compact ? 4 : 7)
        .themeTile(radius: 14, fill: hovering ? Color.white.opacity(0.085) : Theme.tile)
        .onHover { hovering = $0 }
        .notchAnimation(.smooth(duration: 0.2), value: hovering)
        .notchAnimation(.snappy(duration: 0.25), value: done)
    }
}

/// Small circular row action (edit, trash, complete) for task rows.
struct RowButton: View {
    var symbol: String
    var help: String
    var plain = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: plain ? 18 : 11, weight: plain ? .regular : .semibold))
                .frame(width: 24, height: 24)
                .background(plain ? AnyShapeStyle(.clear) : AnyShapeStyle(.white.opacity(0.1)), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }.buttonStyle(.pressable).help(loc(help)).accessibilityLabel(loc(help))
    }
}

struct NotesView: View {
    @Environment(\.notchReduceMotion) private var reduceMotion
    @ObservedObject var store: Store
    @State private var preview: Bool
    init(store: Store) { self.store = store; _preview = State(initialValue: store.galleryFlags.contains("notes-preview")) }
    private var showTrash: Bool { store.notesTrash }
    private var query: String { store.searching ? store.searchQuery.trimmingCharacters(in: .whitespaces) : "" }
    var available: [Note] {
        store.state.notes.filter { showTrash ? $0.deletedAt != nil : $0.deletedAt == nil }
            .filter { query.isEmpty || ($0.title + $0.body).localizedCaseInsensitiveContains(query) }
    }
    var active: UUID? {
        if let id = store.selectedNoteID, available.contains(where: { $0.id == id }) { return id }
        return nil
    }
    var body: some View {
        HStack(spacing: 14) {
            if !store.notesListHidden {
                Group {
                    if available.isEmpty {
                        paneMessage(symbol: showTrash ? "trash" : "note.text", title: showTrash ? "Trash is empty" : (query.isEmpty ? "No notes" : "No matches"),
                                    detail: showTrash ? "Deleted notes stay here for 30 days" : (query.isEmpty ? "Use + to add one" : "Try another search"))
                    } else {
                        ScrollView(showsIndicators: false) { LazyVStack(spacing: 2) { ForEach(available) { noteRow($0) } } }
                    }
                }.frame(width: 200).padding(6).themeTile(radius: 16).transition(.move(edge: .leading).combined(with: .opacity))
            }
            if let id = active, store.state.notes.contains(where: { $0.id == id }) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        TextField("Title", text: binding(id, \.title)).font(.system(size: 15, weight: .semibold)).textFieldStyle(.plain).disabled(showTrash)
                        RowButton(symbol: "doc.on.doc", help: "Copy note") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(binding(id, \.body).wrappedValue, forType: .string); store.tell("Note copied") }
                        RowButton(symbol: "square.and.arrow.up", help: "Export note") { exportNote(id) }
                        RowButton(symbol: showTrash ? "arrow.uturn.backward" : "trash", help: showTrash ? "Restore note" : "Move to Trash") { trash(id) }
                    }
                    if !showTrash { formatBar(id) }
                    if preview || showTrash { NotePreview(store: store, id: id, source: binding(id, \.body)) }
                    else { TextEditor(text: binding(id, \.body)).font(.system(size: store.notesLargeText ? 16 : 13)).scrollContentBackground(.hidden) }
                    SaveStatusLabel(indicator: store.saveIndicator, override: showTrash ? "Trash is kept for 30 days" : nil)
                }.padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, maxHeight: .infinity).themeTile(radius: 16).id(id)
            } else {
                paneMessage(symbol: "note.text.badge.plus", title: "Select a note or add one", detail: nil).themeTile(radius: 16)
                    .onTapGesture { if !showTrash { store.createNote() } }
            }
        }.notchAnimation(.easeOut(duration: 0.18), value: store.notesListHidden)
    }
    /// Formatting, dictation, preview and the Apple Notes copy. Buttons never take the keyboard from the editor.
    private func formatBar(_ id: UUID) -> some View {
        HStack(spacing: 2) {
            ForEach([(NoteMarkdown.Style.bold, "bold", "Bold"), (.italic, "italic", "Italic"), (.heading, "textformat.size", "Heading"), (.bullet, "list.bullet", "Bulleted list"),
                     (.checkbox, "checklist", "Checklist"), (.quote, "text.quote", "Quote"), (.code, "chevron.left.forwardslash.chevron.right", "Code")], id: \.1) { style, symbol, help in
                RowButton(symbol: symbol, help: help) { if preview { preview = false }; store.format(style) }.opacity(preview ? 0.4 : 1)
            }
            Divider().frame(height: 14).opacity(0.3).padding(.horizontal, 4)
            RowButton(symbol: "mic", help: "Dictate") { if preview { preview = false }; store.dictateIntoNote() }
            Spacer()
            RowButton(symbol: preview ? "pencil" : "eye", help: preview ? "Edit" : "Preview") { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { preview.toggle() } }
            RowButton(symbol: "note.text.badge.plus", help: "Send to Apple Notes") { store.sendToAppleNotes(id) }
        }
    }
    private func noteRow(_ note: Note) -> some View {
        Button { store.selectedNoteID = note.id } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(note.title.isEmpty ? "Untitled" : note.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text(note.body.isEmpty ? "No text yet" : note.body).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6).padding(.horizontal, 8)
                .background(active == note.id ? AnyShapeStyle(Theme.accent.opacity(0.18)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .contentShape(Rectangle())
        }.buttonStyle(.pressable).contextMenu { Button(showTrash ? "Restore note" : "Move to Trash") { trash(note.id) } }
    }
    private func paneMessage(symbol: String, title: String, detail: String?) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(.secondary)
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
            if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(.secondary) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
    }
    private func trash(_ id: UUID) {
        guard let index = store.state.notes.firstIndex(where: { $0.id == id }) else { return }
        store.state.notes[index].deletedAt = showTrash ? nil : Date()
        store.tell(showTrash ? "Note restored" : "Note moved to Trash · Restore it within 30 days")
    }
    private func binding(_ id: UUID, _ key: WritableKeyPath<Note, String>) -> Binding<String> {
        Binding(get: { store.state.notes.first(where: { $0.id == id })?[keyPath: key] ?? "" }, set: { value in
            if let index = store.state.notes.firstIndex(where: { $0.id == id }) { store.state.notes[index][keyPath: key] = value; store.state.notes[index].updated = Date() }
        })
    }
    private func exportNote(_ id: UUID) {
        guard let note = store.state.notes.first(where: { $0.id == id }) else { return }
        let panel = NSSavePanel(); panel.nameFieldStringValue = "Note.txt"; panel.allowedContentTypes = [.plainText]
        if panel.runModal() == .OK, let url = panel.url {
            do { try (note.title + "\n\n" + note.body).write(to: url, atomically: true, encoding: .utf8); store.tell("Note exported") }
            catch { store.tell(error.localizedDescription) }
        }
    }
}

struct FocusView: View {
    @ObservedObject var store: Store
    private var focus: FocusTimer { store.state.focus }
    @State private var dragging: FocusPhase?
    @State private var dragOffset: CGFloat = 0
    private let rowHeight: CGFloat = 32
    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(store.state.preferences.focusPhases, id: \.self) { phase in
                    phaseRow(phase)
                        .offset(y: dragging == phase ? dragOffset : 0).zIndex(dragging == phase ? 1 : 0)
                }
            }.frame(width: 210).padding(.horizontal, 12).frame(maxHeight: .infinity).themeTile(radius: 18)
                .notchAnimation(.spring(response: 0.25, dampingFraction: 0.85), value: store.state.preferences.focusPhases)
            HStack(spacing: 22) {
                CircleButton(symbol: "arrow.counterclockwise", help: "Reset") { store.state.focus.reset() }
                TimerDial(progress: 1 - focus.remaining(at: store.now) / focus.duration, label: dialLabel, running: focus.deadline != nil, tint: focus.phase == .work ? Theme.accent : Theme.breakTint) {
                    store.state.focus.toggle(at: store.now)
                }.frame(width: 96, height: 96)
                CircleButton(symbol: "forward.fill", help: "Skip") { store.state.focus.advance(completed: false) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).themeTile(radius: 18)
        }.padding(.top, 4)
    }
    private var dialLabel: String {
        let remaining = focus.remaining(at: store.now)
        return focus.deadline == nil && focus.pausedRemaining == nil ? "\(Int(focus.duration / 60))m" : clockText(remaining)
    }
    private func info(_ phase: FocusPhase) -> (String, String, Color, WritableKeyPath<FocusTimer, Int>, ClosedRange<Int>) {
        switch phase {
        case .work: return ("Work", "briefcase.fill", Theme.accent, \.workMinutes, 1...120)
        case .shortBreak: return ("Short Break", "cup.and.saucer.fill", Theme.breakTint, \.breakMinutes, 1...60)
        case .longBreak: return ("Long Break", "leaf.fill", Theme.breakTint, \.longBreakMinutes, 1...90)
        }
    }
    private func phaseRow(_ phase: FocusPhase) -> some View {
        let (title, symbol, tint, minutes, range) = info(phase)
        let current = focus.phase == phase, editing = store.pomodoroEditing
        return HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(current ? tint : .white.opacity(0.8)).frame(width: 22)
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(current ? tint : .white).lineLimit(1)
            Spacer(minLength: 4)
            if editing {
                HStack(spacing: 2) {
                    RowButton(symbol: "minus", help: "Shorter") { store.state.focus[keyPath: minutes] = max(range.lowerBound, focus[keyPath: minutes] - 1); store.state.focus.reset() }
                    Text("\(focus[keyPath: minutes])m").font(.system(size: 12, weight: .semibold)).monospacedDigit().frame(width: 34)
                    RowButton(symbol: "plus", help: "Longer") { store.state.focus[keyPath: minutes] = min(range.upperBound, focus[keyPath: minutes] + 1); store.state.focus.reset() }
                }
            } else {
                Text("\(focus[keyPath: minutes])m").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            }
            Image(systemName: "line.3.horizontal").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(editing ? 0.8 : 0.45))
                .frame(width: 18, height: rowHeight).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 3)
                    .onChanged { dragging = phase; dragOffset = $0.translation.height }
                    .onEnded { value in
                        let steps = Int((value.translation.height / rowHeight).rounded())
                        dragging = nil; dragOffset = 0
                        store.state.preferences.moveFocusPhase(phase, by: steps)
                    })
                .help("Drag to reorder")
        }.frame(height: rowHeight).contentShape(Rectangle())
            .onTapGesture {
                guard focus.deadline == nil, !editing else { return }
                store.state.focus.reset(); store.state.focus.phase = phase
            }
            .help(focus.deadline == nil ? "Switch to \(title)" : "Pause the timer to switch")
    }
}

/// Tick-mark dial with a thick progress arc and a knob at its end; the center toggles start/pause.
struct TimerDial: View {
    var progress: Double
    var label: String
    var running: Bool
    var tint: Color
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            GeometryReader { geometry in
                let size = min(geometry.size.width, geometry.size.height), radius = size / 2 - 4
                let fraction = max(0, min(1, progress)), angle = Angle.degrees(fraction * 360 - 90)
                ZStack {
                    ForEach(0..<60, id: \.self) { tick in
                        Rectangle().fill(.white.opacity(tick % 5 == 0 ? 0.35 : 0.15)).frame(width: 1, height: tick % 5 == 0 ? 7 : 4)
                            .offset(y: -(radius - 9)).rotationEffect(.degrees(Double(tick) * 6))
                    }
                    Circle().stroke(.white.opacity(0.06), lineWidth: 6).frame(width: radius * 2, height: radius * 2)
                    Circle().trim(from: 0, to: max(0.001, fraction)).stroke(tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90)).frame(width: radius * 2, height: radius * 2)
                    Circle().fill(.white).frame(width: 10, height: 10).shadow(color: .black.opacity(0.4), radius: 2)
                        .offset(x: cos(angle.radians) * radius, y: sin(angle.radians) * radius)
                    VStack(spacing: 1) {
                        Text(label).font(Theme.numerals(20))
                        Image(systemName: running ? "pause.fill" : "play.fill").font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                }.frame(width: geometry.size.width, height: geometry.size.height)
            }.contentShape(Circle())
        }.buttonStyle(.pressable).help(running ? "Pause" : "Start")
    }
}

struct DayView: View {
    @ObservedObject var store: Store
    @ObservedObject var calendar: CalendarService
    private var todayEvents: [AgendaItem] { calendar.events.filter { Calendar.current.isDateInToday($0.date) && !$0.allDay }.sorted { $0.date < $1.date } }
    private var dueReminders: [EKReminder] { calendar.reminders.filter { $0.dueDateComponents?.date.map { Calendar.current.isDateInToday($0) } == true } }
    var body: some View {
        let total = todayEvents.count + dueReminders.count
        let done = todayEvents.filter { $0.end < store.now }.count + dueReminders.filter(\.isCompleted).count
        HStack(spacing: 8) {
            if !store.dayTimelineOnly {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Today").font(.system(size: 15, weight: .semibold))
                    Text(store.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())).font(.system(size: 11)).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Text("Completion").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    HStack { Text("\(done) of \(total) done"); Spacer(); Text("\(total == 0 ? 0 : done * 100 / total)%") }.font(.system(size: 11)).foregroundStyle(.secondary)
                    ProgressView(value: Double(done), total: Double(max(1, total))).tint(Theme.accent)
                }.frame(width: 200).padding(12).frame(maxHeight: .infinity).themeTile(radius: 18).transition(.move(edge: .leading).combined(with: .opacity))
            }
            if todayEvents.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(calendar.calendarGranted ? "Nothing else scheduled today" : "Connect Calendar to see your day").foregroundStyle(.secondary)
                    Text("\(Int((1 - Day.progress(store.now)) * 100))% of the day left").font(.system(size: 15, weight: .semibold))
                }.frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            ForEach(Array(todayEvents.enumerated()), id: \.element.id) { index, event in
                                timelineRow(event, last: index == todayEvents.count - 1).id(event.id)
                            }
                        }.padding(.horizontal, 14).padding(.vertical, 6)
                    }.onAppear {
                        if let current = todayEvents.first(where: { $0.end > store.now }) { proxy.scrollTo(current.id, anchor: .top) }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity).themeTile(radius: 18)
            }
        }.padding(.top, 4).notchAnimation(.smooth(duration: 0.25), value: store.dayTimelineOnly)
    }
    private func timelineRow(_ event: AgendaItem, last: Bool) -> some View {
        let color = Color(nsColor: event.color), finished = event.end < store.now, now = event.date <= store.now && !finished
        let format = Date.FormatStyle.dateTime.hour(.twoDigits(amPM: .omitted)).minute()
        return HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .trailing) {
                Text(event.date.formatted(format))
                Spacer(minLength: 0)
                Text(event.end.formatted(format))
            }.font(Theme.numerals(12, .medium)).foregroundStyle(.secondary).frame(width: 44).padding(.vertical, 2)
            VStack(spacing: 0) {
                Capsule().fill(color.opacity(finished ? 0.45 : 1)).frame(width: 26, height: 76)
                    .overlay { Image(systemName: "calendar").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white) }
                if !last {
                    Line().stroke(color.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [4, 4])).frame(width: 2, height: 18)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("\(event.date.formatted(date: .omitted, time: .shortened)) - \(event.end.formatted(date: .omitted, time: .shortened)) (\(durationText(event.end.timeIntervalSince(event.date))))")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(event.title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                    if event.recurring { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 11)).foregroundStyle(.secondary).help("Repeats") }
                }
                if now { Text("Happening now").font(.system(size: 11)).foregroundStyle(.green) }
                else if !finished { Text("Starts in \(durationText(event.date.timeIntervalSince(store.now)))").font(.system(size: 11)).foregroundStyle(Theme.accent) }
            }.padding(.top, 2)
            Spacer(minLength: 8)
            ZStack {
                Circle().stroke(color, lineWidth: 2)
                if finished { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(color) }
                else if now { Circle().trim(from: 0, to: store.now.timeIntervalSince(event.date) / max(60, event.end.timeIntervalSince(event.date))).stroke(color, lineWidth: 5).rotationEffect(.degrees(-90)).padding(4) }
            }.frame(width: 22, height: 22).padding(.top, 6).padding(.trailing, 4)
                .help(finished ? "Done" : now ? "In progress" : "Upcoming")
        }.frame(height: last ? 80 : 98, alignment: .top)
    }
}

/// Vertical line used for the dashed timeline connector.
struct Line: Shape {
    func path(in rect: CGRect) -> Path { Path { $0.move(to: CGPoint(x: rect.midX, y: 0)); $0.addLine(to: CGPoint(x: rect.midX, y: rect.height)) } }
}

struct UsageView: View {
    @ObservedObject var store: Store
    var total: Double { store.state.usage.reduce(0) { $0 + $1.seconds } }
    private let accent = Theme.accent
    var body: some View {
        HStack(spacing: 8) {
            if !store.usageSidebarHidden {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Insights").font(.system(size: 13, weight: .bold))
                    if store.state.preferences.usageEnabled {
                        insight("Active today", durationText(total))
                        insight("App switches", "\(store.state.usage.reduce(0) { $0 + $1.switches })")
                        if let top = store.state.usage.max(by: { $0.seconds < $1.seconds }) { insight("Most used", top.name) }
                    }
                    Spacer(minLength: 4)
                    Button { store.showSettings?() } label: {
                        HStack { Image(systemName: "gearshape"); Text("Settings"); Spacer(); Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)) }
                            .font(.system(size: 12, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 7)
                            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }.buttonStyle(.pressable)
                }.frame(width: 170).padding(12).frame(maxHeight: .infinity).themeTile(radius: 18).transition(.move(edge: .leading).combined(with: .opacity))
            }
            if !store.state.preferences.usageEnabled {
                VStack(spacing: 8) {
                    Image(systemName: "chart.pie").font(.system(size: 34, weight: .light)).foregroundStyle(accent)
                    Text("Tracking is off").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    Text("Enable tracking to see usage analytics. Only on this Mac; pauses when idle.").font(.system(size: 11)).foregroundStyle(.secondary)
                    Button { store.state.preferences.usageEnabled = true } label: {
                        Text("Enable tracking").font(.system(size: 12, weight: .semibold)).padding(.horizontal, 14).padding(.vertical, 6)
                            .background(accent.opacity(0.35), in: Capsule())
                    }.buttonStyle(.pressable).padding(.top, 2)
                }.frame(maxWidth: .infinity, maxHeight: .infinity).themeTile(radius: 18)
            } else {
                let top = Array(store.state.usage.sorted { $0.seconds > $1.seconds }.prefix(8))
                if top.isEmpty { Text("No app time recorded yet today").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity) }
                else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 8) {
                            ForEach(top) { item in
                                HStack(spacing: 10) {
                                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.bundleID) {
                                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 20, height: 20)
                                    } else { Image(systemName: "app").frame(width: 20, height: 20) }
                                    Text(item.name).font(.system(size: 12, weight: .semibold)).lineLimit(1).frame(width: 120, alignment: .leading)
                                    GeometryReader { geometry in
                                        Capsule().fill(accent).frame(width: max(4, geometry.size.width * item.seconds / max(1, top[0].seconds)))
                                            .frame(maxHeight: .infinity, alignment: .center)
                                    }.frame(height: 8).background(.white.opacity(0.07), in: Capsule())
                                    Text(durationText(item.seconds)).font(Theme.numerals(11, .medium)).foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
                                }
                            }
                        }.padding(.horizontal, 14).padding(.vertical, 10)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity).themeTile(radius: 18)
                }
            }
        }.padding(.top, 4).notchAnimation(.smooth(duration: 0.25), value: store.usageSidebarHidden)
    }
    private func insight(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 10)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 13, weight: .semibold)).lineLimit(1)
        }
    }
}

struct HealthView: View {
    @Environment(\.notchReduceMotion) private var reduceMotion
    @ObservedObject var store: Store
    @State private var showWeek: Bool
    init(store: Store) { self.store = store; _showWeek = State(initialValue: store.galleryFlags.contains("health-week")) }
    private var prefs: Preferences { store.state.preferences }
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                MiniSegmented(selection: Binding(get: { showWeek ? 1 : 0 }, set: { value in withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { showWeek = value == 1 } }), options: ["Today", "This Week"])
                Spacer()
                if showWeek {
                    Menu {
                        Button("Export as CSV…") { export(csv: true) }
                        Button("Export as JSON…") { export(csv: false) }
                    } label: { Label("Export", systemImage: "square.and.arrow.up") }
                        .menuStyle(.borderlessButton).fixedSize().font(.system(size: 11))
                }
            }
            if showWeek { week } else { today }
        }.padding(.top, 4)
    }
    private var days: [HealthDay] { HealthHistory.recent(days: 7, today: store.state.health, history: store.state.healthHistory ?? []) }
    private var week: some View {
        let report = HealthHistory.report(days, waterGoal: prefs.dailyWaterGoal, breakGoal: prefs.dailyBreakGoal, mindfulGoalMinutes: prefs.dailyMindfulGoal)
        return HStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 9) {
                ForEach(days, id: \.day) { day in
                    let fraction = min(1, Double(day.water) / Double(prefs.dailyWaterGoal))
                    VStack(spacing: 4) {
                        ZStack(alignment: .bottom) {
                            Capsule().fill(.white.opacity(0.07))
                            Capsule().fill(day.water >= prefs.dailyWaterGoal ? Color.cyan : Color.cyan.opacity(0.55)).frame(height: max(4, 44 * fraction))
                        }.frame(width: 16, height: 44)
                        Text(weekday(day.day)).font(.system(size: 9, weight: day.day == store.state.health.day ? .bold : .regular)).foregroundStyle(.secondary)
                    }.help(loc("%d glasses · %d breaks", day.water, day.breaks))
                }
            }.padding(.horizontal, 16).padding(.vertical, 10).frame(maxHeight: .infinity).themeTile(radius: 18)
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 18) {
                    stat("drop.fill", .cyan, "\(report.water)", "glasses")
                    stat("figure.walk", .pink, "\(report.breaks)", "breaks")
                    stat("wind", .green, "\(report.mindfulMinutes)", "mindful min")
                }
                Text(report.waterStreak > 1 ? loc("Water goal streak: %d", report.waterStreak) : loc("Water goal met on %d of 7 days", report.waterDays))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }.padding(.horizontal, 16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).themeTile(radius: 18)
        }
    }
    private func stat(_ symbol: String, _ tint: Color, _ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label { Text(value).font(Theme.numerals(20)) } icon: { Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(tint) }
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }
    private func weekday(_ key: String) -> String {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let date = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return "" }
        return date.formatted(.dateTime.weekday(.narrow))
    }
    private func export(csv: Bool) {
        let all = ((store.state.healthHistory ?? []) + [store.state.health]).sorted { $0.day < $1.day }
        let panel = NSSavePanel(); panel.nameFieldStringValue = csv ? "OpenNotch Health.csv" : "OpenNotch Health.json"
        panel.allowedContentTypes = [csv ? .commaSeparatedText : .json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            if csv { try HealthHistory.csv(all).write(to: url, atomically: true, encoding: .utf8) }
            else { try HealthHistory.json(all).write(to: url, options: .atomic) }
            store.tell("Health history exported")
        } catch { store.tell(error.localizedDescription) }
    }
    private var today: some View {
        HStack(spacing: 8) {
            HStack(spacing: 16) {
                ring("Water", value: Double(store.state.health.water) / Double(store.state.preferences.dailyWaterGoal), text: "\(store.state.health.water)/\(store.state.preferences.dailyWaterGoal)", color: .cyan)
                ring("Breaks", value: Double(store.state.health.breaks) / Double(store.state.preferences.dailyBreakGoal), text: "\(store.state.health.breaks)/\(store.state.preferences.dailyBreakGoal)", color: .pink)
                ring("Mindful", value: Double(store.state.health.mindfulSeconds) / Double(store.state.preferences.dailyMindfulGoal * 60), text: "\(store.state.health.mindfulSeconds / 60)m", color: .green)
            }.padding(.horizontal, 18).frame(maxHeight: .infinity).themeTile(radius: 18)
            VStack(alignment: .leading, spacing: 8) {
                if let start = store.healthSessionStart {
                    let elapsed = store.now.timeIntervalSince(start)
                    Text(store.healthSessionMindful ? (Int(elapsed) % 10 < 4 ? "Breathe in…" : "Breathe out…") : "Stand, stretch, look away.").font(.system(size: 15, weight: .semibold))
                    ProgressView(value: min(60, max(0, elapsed)), total: 60).tint(.green)
                    HStack { Text(loc("%d seconds left", max(0, 60 - Int(elapsed)))).foregroundStyle(.secondary); Spacer(); Button("End") { store.healthSessionStart = nil }.controlSize(.small) }
                } else {
                    Text("Last break \(durationText(store.now.timeIntervalSince(store.state.health.lastBreak))) ago").font(.system(size: 11)).foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        pill("drop.fill", "Water", .cyan) { store.state.health.water += 1 }
                        pill("wind", "Breathe", .green) { store.healthSessionMindful = true; store.healthSessionStart = store.now }
                        pill("figure.walk", "Move", .pink) { store.healthSessionMindful = false; store.healthSessionStart = store.now }
                    }
                    Button("Undo water") { store.state.health.water = max(0, store.state.health.water - 1) }.buttonStyle(.pressable).font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }.padding(.horizontal, 16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).themeTile(radius: 18)
        }
    }
    private func pill(_ symbol: String, _ title: String, _ tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: symbol).font(.system(size: 11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 5).background(tint.opacity(0.18), in: Capsule()).foregroundStyle(tint) }.buttonStyle(.pressable)
    }
    private func ring(_ title: String, value: Double, text: String, color: Color) -> some View {
        VStack(spacing: 5) {
            ZStack { Circle().stroke(color.opacity(0.15), lineWidth: 5); Circle().trim(from: 0, to: min(1, value)).stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90)); Text(text).font(.system(size: 12, weight: .semibold)) }.frame(width: 54, height: 54)
            Text(title).font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }
}

/// A note rendered from its Markdown: headings, lists, quotes, code, and checkboxes you can tick.
struct NotePreview: View {
    @ObservedObject var store: Store
    let id: UUID
    @Binding var source: String
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(NoteMarkdown.blocks(source).enumerated()), id: \.offset) { _, block in row(block) }
            }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
        }
    }
    private func inline(_ text: String) -> Text {
        Text((try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text))
    }
    @ViewBuilder private func row(_ block: NoteMarkdown.Block) -> some View {
        let size: CGFloat = store.notesLargeText ? 16 : 13
        switch block {
        case .heading(let level, let text): inline(text).font(.system(size: size + CGFloat(max(0, 4 - level * 2)) + 1, weight: .semibold))
        case .bullet(let text): HStack(alignment: .firstTextBaseline, spacing: 7) { Text("•").foregroundStyle(.secondary); inline(text) }.font(.system(size: size))
        case .checkbox(let checked, let text, let line):
            Button { source = NoteMarkdown.toggleCheckbox(in: source, line: line) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Image(systemName: checked ? "checkmark.circle.fill" : "circle").foregroundStyle(checked ? Theme.accent : .secondary)
                    inline(text).strikethrough(checked).foregroundStyle(checked ? .secondary : .primary)
                }.font(.system(size: size)).contentShape(Rectangle())
            }.buttonStyle(.plain)
        case .quote(let text):
            HStack(spacing: 8) { RoundedRectangle(cornerRadius: 1).fill(Theme.accent.opacity(0.6)).frame(width: 2); inline(text).foregroundStyle(.secondary) }.font(.system(size: size))
        case .code(let text): Text(text).font(.system(size: size - 1, design: .monospaced)).padding(8).frame(maxWidth: .infinity, alignment: .leading).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
        case .paragraph(let text): inline(text).font(.system(size: size))
        case .blank: Color.clear.frame(height: 4)
        }
    }
}

/// The save state under the note editor; only this label re-renders as saves start and finish.
struct SaveStatusLabel: View {
    @ObservedObject var indicator: SaveIndicator
    var override: String?
    var body: some View { Text(override ?? indicator.status).font(.system(size: 9)).foregroundStyle(.secondary) }
}
