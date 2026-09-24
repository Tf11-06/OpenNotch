import SwiftUI
import AppKit
import NotchCore
import EventKit
import UniformTypeIdentifiers

struct MediaView: View {
    @ObservedObject var service: MediaService
    @ObservedObject var store: Store
    @State private var scrubPosition: Double?
    @State private var scrubTrack = ""
    var body: some View {
        if !store.state.preferences.mediaEnabled {
            VStack {
                EmptyState(symbol: "music.note", title: "Your music, a little closer", detail: "Enable Music or Spotify in Settings. macOS will ask for Automation access.")
                Button("Open Settings") { store.showSettings?() }.buttonStyle(.bordered)
            }
        } else {
            HStack(spacing: 24) {
                Group {
                    if let art = service.artwork { Image(nsImage: art).resizable().scaledToFill() }
                    else { Image(systemName: "music.note").font(.system(size: 45)).frame(maxWidth: .infinity, maxHeight: .infinity).background(.white.opacity(0.07)) }
                }.frame(width: 120, height: 120).clipShape(RoundedRectangle(cornerRadius: 15))
                VStack(alignment: .leading, spacing: 9) {
                    Text(store.state.preferences.mediaApp.uppercased()).font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                    Text(service.title).font(.system(size: 20, weight: .semibold)).lineLimit(1)
                    Text(service.artist).foregroundStyle(.secondary).lineLimit(1)
                    Slider(value: Binding(get: { scrubPosition ?? service.elapsed(at: store.now) }, set: { scrubPosition = $0 }), in: 0...max(1, service.duration), onEditingChanged: { editing in
                        if editing { scrubTrack = service.title + service.artist }
                        else {
                            if scrubTrack == service.title + service.artist, let position = scrubPosition {
                                Task { await service.seek(to: position, app: store.state.preferences.mediaApp) }
                            }
                            scrubPosition = nil
                        }
                    }).tint(.white).disabled(service.duration <= 0 || service.controlling).accessibilityLabel("Playback position")
                    HStack { Text(clockText(scrubPosition ?? service.elapsed(at: store.now))); Spacer(); Text(clockText(service.duration)) }.font(.system(size: 9)).foregroundStyle(.secondary)
                    HStack(spacing: 25) {
                        transport("previous track", "backward.fill")
                        transport("playpause", service.playing ? "pause.circle.fill" : "play.circle.fill", size: 34)
                        transport("next track", "forward.fill")
                        Spacer()
                        Button("Open player") { NSWorkspace.shared.open(URL(string: store.state.preferences.mediaApp == "Spotify" ? "spotify:" : "music:")!) }.foregroundStyle(.secondary)
                    }
                    if let error = service.error { Text(error).font(.system(size: 9)).foregroundStyle(.orange).lineLimit(2) }
                }
            }.padding(.horizontal, 12)
        }
    }
    private func transport(_ command: String, _ symbol: String, size: CGFloat = 18) -> some View {
        Button { Task { await service.control(command, app: store.state.preferences.mediaApp) } } label: { Image(systemName: symbol).font(.system(size: size)) }.help(command).disabled(service.controlling)
    }
}

struct AgendaView: View {
    @ObservedObject var service: CalendarService
    @State private var query = ""
    @State private var onlyToday = false
    var filtered: [AgendaItem] {
        service.events.filter { (!onlyToday || Calendar.current.isDateInToday($0.date)) &&
            (query.isEmpty || "\($0.title) \($0.detail) \($0.calendarName)".localizedCaseInsensitiveContains(query)) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                TextField("Search events, locations, notes…", text: $query).textFieldStyle(.roundedBorder)
                Toggle("Today", isOn: $onlyToday).toggleStyle(.checkbox)
                Button { service.refresh() } label: { Image(systemName: "arrow.clockwise") }.help("Refresh calendar")
            }
            if !service.calendarGranted {
                EmptyState(symbol: "calendar", title: "Make room for your day", detail: service.message)
                Button("Connect Calendar") { Task { await service.requestCalendar() } }.buttonStyle(.borderedProminent)
            } else if filtered.isEmpty { EmptyState(symbol: "calendar", title: "A little breathing room", detail: query.isEmpty ? "No events in the next seven days." : "No events match your search.") }
            else {
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(filtered) { event in
                            HStack(spacing: 10) {
                                RoundedRectangle(cornerRadius: 2).fill(Color(nsColor: event.color)).frame(width: 3)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(event.title).fontWeight(.medium)
                                    Text(event.calendarName + (event.detail.isEmpty ? "" : " · " + event.detail)).foregroundStyle(.secondary).font(.system(size: 9)).lineLimit(1)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 3) {
                                    Text(event.date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                                    if event.allDay { Text("All day").foregroundStyle(.secondary) } else { Text(event.date, style: .time).foregroundStyle(.secondary) }
                                }.font(.system(size: 9))
                                if let url = event.url, ["https", "http"].contains(url.scheme ?? "") {
                                    Button("Open") { NSWorkspace.shared.open(url) }.buttonStyle(.bordered)
                                }
                            }.padding(9).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 8)).frame(minHeight: 43)
                        }
                    }
                }
            }
        }
    }
}

struct TodoView: View {
    @ObservedObject var store: Store
    @ObservedObject var calendar: CalendarService
    private var source: Int { store.taskSource }
    @State private var showDone = false
    @State private var editing: UUID?
    @State private var renameDraft = ""
    private var matchingReminders: [EKReminder] {
        calendar.reminders.filter {
            (showDone || !$0.isCompleted) && (store.reminderListID.isEmpty || $0.calendar.calendarIdentifier == store.reminderListID) &&
            (store.taskQuery.isEmpty || ($0.title ?? "").localizedCaseInsensitiveContains(store.taskQuery))
        }.sorted {
            let lhs = $0.dueDateComponents.flatMap { Calendar.current.date(from: $0) } ?? .distantFuture
            let rhs = $1.dueDateComponents.flatMap { Calendar.current.date(from: $0) } ?? .distantFuture
            return lhs < rhs
        }
    }
    private var matchingLocal: [Todo] {
        store.state.todos.filter {
            (source == 2 ? $0.deletedAt != nil : $0.deletedAt == nil && (showDone || !$0.completed)) &&
            (store.taskQuery.isEmpty || $0.title.localizedCaseInsensitiveContains(store.taskQuery))
        }
    }
    var body: some View {
        VStack(spacing: 9) {
            HStack {
                Picker("List", selection: $store.taskSource) { Text("Local").tag(0); Text("Reminders").tag(1); Text("Trash").tag(2) }.pickerStyle(.segmented).frame(width: 260)
                Spacer()
                if source != 2 { Toggle("Done", isOn: $showDone).toggleStyle(.checkbox) }
                Text("\(store.state.todos.filter { !$0.completed && $0.deletedAt == nil }.count) local tasks left").foregroundStyle(.secondary)
            }
            if source != 2 {
                HStack {
                    TextField("What needs doing?", text: $store.taskDraft).textFieldStyle(.roundedBorder).onSubmit(add)
                    if source == 1 && calendar.remindersGranted {
                        Toggle("Due", isOn: $store.reminderHasDueDate).toggleStyle(.checkbox)
                        if store.reminderHasDueDate { DatePicker("Due date", selection: $store.reminderDueDate, displayedComponents: .date).labelsHidden().frame(width: 115) }
                    }
                    Button(action: add) { Image(systemName: "plus.circle.fill").font(.system(size: 20)) }.help("Add task").disabled(store.taskDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (source == 1 && !calendar.canAddReminder(to: store.reminderListID)))
                }
            }
            if source != 1 || calendar.remindersGranted {
                HStack {
                    TextField("Search tasks", text: $store.taskQuery).textFieldStyle(.roundedBorder)
                    if source == 1 {
                        Picker("List", selection: $store.reminderListID) {
                            Text("All lists · add to default").tag("")
                            ForEach(calendar.reminderLists) { list in Text(list.name + (list.writable ? "" : " · Read-only")).tag(list.id) }
                            if !store.reminderListID.isEmpty && !calendar.reminderLists.contains(where: { $0.id == store.reminderListID }) { Text("Unavailable list").tag(store.reminderListID) }
                        }.labelsHidden().frame(width: 220)
                    }
                }
            }
            if source == 1 {
                if !calendar.remindersGranted {
                    EmptyState(symbol: "checklist", title: "Your Reminders lists", detail: "Read and complete the tasks already on your Mac.")
                    Button("Connect Reminders") { Task { await calendar.requestReminders() } }.buttonStyle(.bordered)
                } else {
                    if matchingReminders.isEmpty { Text("No reminders match this view.").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity) }
                    else { ScrollView { LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(matchingReminders, id: \.calendarItemIdentifier) { reminder in
                            HStack {
                                Button { calendar.complete(reminder) } label: { Image(systemName: reminder.isCompleted ? "checkmark.circle.fill" : "circle") }
                                    .disabled(!reminder.calendar.allowsContentModifications).help(reminder.isCompleted ? "Mark incomplete" : "Complete reminder")
                                Text(reminder.title ?? "Untitled").strikethrough(reminder.isCompleted).lineLimit(2)
                                Spacer()
                                VStack(alignment: .trailing, spacing: 3) {
                                    Text(reminder.calendar.title)
                                    if let components = reminder.dueDateComponents, let date = Calendar.current.date(from: components) {
                                        Text(date, format: .dateTime.month(.abbreviated).day())
                                            .foregroundStyle(!reminder.isCompleted && date < Calendar.current.startOfDay(for: store.now) ? Color.orange : Color.secondary)
                                    }
                                }.foregroundStyle(.secondary).font(.system(size: 10))
                            }.padding(7)
                        }
                    } } }
                    if !calendar.message.isEmpty { Text(calendar.message).foregroundStyle(.orange).font(.caption) }
                }
            } else {
                let rows = matchingLocal
                if rows.isEmpty { EmptyState(symbol: source == 2 ? "trash" : "checkmark.circle", title: source == 2 ? "Trash is empty" : "All clear", detail: source == 2 ? "Deleted local tasks are kept for 30 days." : "Capture your next task above.") }
                else { ScrollView { LazyVStack(spacing: 4) {
                    ForEach(rows) { task in
                        HStack {
                            Button { update(task) { $0.completed.toggle(); $0.completedAt = $0.completed ? Date() : nil } } label: { Image(systemName: task.completed ? "checkmark.circle.fill" : "circle").foregroundStyle(task.completed ? .green : .gray) }.disabled(source == 2).help("Complete task")
                            if editing == task.id {
                                TextField("Task", text: $renameDraft).textFieldStyle(.roundedBorder).onSubmit { rename(task) }
                                Button("Save") { rename(task) }
                            } else {
                                Text(task.title).strikethrough(task.completed).foregroundStyle(task.completed ? .secondary : .primary).lineLimit(2)
                                    .contextMenu { if source != 2 { Button("Rename") { renameDraft = task.title; editing = task.id } } }
                            }
                            Spacer()
                            if source == 2 { Button("Restore") { update(task) { $0.deletedAt = nil } } }
                            else { Button { update(task) { $0.deletedAt = Date() } } label: { Image(systemName: "trash") }.help("Move to trash") }
                        }.padding(9).background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
                    }
                } } }
            }
        }
    }
    private func add() {
        let value = store.taskDraft.trimmingCharacters(in: .whitespacesAndNewlines); guard !value.isEmpty else { return }
        if source == 1 {
            guard calendar.addReminder(value, listID: store.reminderListID, dueDate: store.reminderHasDueDate ? store.reminderDueDate : nil) else { store.tell(calendar.message); return }
        } else { store.addTodo(value) }
        store.taskDraft = ""
    }
    private func rename(_ todo: Todo) {
        let value = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        update(todo) { $0.title = value }; editing = nil
    }
    private func update(_ todo: Todo, _ mutation: (inout Todo) -> Void) {
        if let index = store.state.todos.firstIndex(where: { $0.id == todo.id }) { mutation(&store.state.todos[index]) }
    }
}

struct NotesView: View {
    @ObservedObject var store: Store
    @State private var query = ""
    @State private var showTrash = false
    var available: [Note] { store.state.notes.filter { showTrash ? $0.deletedAt != nil : $0.deletedAt == nil } }
    var active: UUID? {
        if let id = store.selectedNoteID, available.contains(where: { $0.id == id }) { return id }
        return available.first?.id
    }
    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 8) {
                HStack {
                    TextField("Find a note", text: $query).textFieldStyle(.roundedBorder)
                    Button { showTrash = false; store.createNote() } label: { Image(systemName: "square.and.pencil") }.help("New note")
                }
                Toggle("Trash", isOn: $showTrash).toggleStyle(.checkbox).frame(maxWidth: .infinity, alignment: .leading)
                ScrollView { LazyVStack(spacing: 4) {
                    ForEach(available.filter { query.isEmpty || ($0.title + $0.body).localizedCaseInsensitiveContains(query) }) { note in
                        Button { store.selectedNoteID = note.id } label: {
                            HStack(alignment: .top, spacing: 8) {
                                Circle().fill(active == note.id ? Color.blue : .gray).frame(width: 7, height: 7).padding(.top, 4)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(note.title.isEmpty ? "Untitled" : note.title).fontWeight(.semibold).foregroundStyle(active == note.id ? Color.blue : .primary).lineLimit(1)
                                    Text(note.body.isEmpty ? "No text yet" : note.body).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8).padding(.horizontal, 3)
                        }.contextMenu { Button(showTrash ? "Restore note" : "Move to Trash") { trash(note.id) } }
                    }
                } }
            }.frame(width: 180)
            Divider()
            if let id = active, store.state.notes.contains(where: { $0.id == id }) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TextField("Title", text: binding(id, \.title)).font(.system(size: 15, weight: .semibold)).textFieldStyle(.plain).disabled(showTrash)
                        Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(binding(id, \.body).wrappedValue, forType: .string); store.tell("Note copied") } label: { Image(systemName: "doc.on.doc") }.help("Copy note")
                        Button { exportNote(id) } label: { Image(systemName: "square.and.arrow.up") }.help("Export note")
                        Button { trash(id) } label: { Image(systemName: showTrash ? "arrow.uturn.backward" : "trash") }.help(showTrash ? "Restore note" : "Move to Trash")
                    }
                    TextEditor(text: binding(id, \.body)).font(.system(size: 13)).scrollContentBackground(.hidden).disabled(showTrash)
                    Text(showTrash ? "Trash is kept for 30 days" : store.saveStatus).font(.system(size: 9)).foregroundStyle(.secondary)
                }.padding(12).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16)).id(id)
            } else { EmptyState(symbol: "note.text", title: "A thought worth keeping", detail: "Create a note with the compose button.") }
        }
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
    var body: some View {
        HStack(spacing: 35) {
            VStack(alignment: .leading, spacing: 12) {
                Text(store.state.focus.phase == .work ? "One thing at a time." : "You’ve earned a pause.").font(.system(size: 21, weight: .medium))
                Text("\(store.state.focus.completedSessions) focus sessions completed").foregroundStyle(.secondary)
                HStack {
                    Button { store.state.focus.toggle(at: store.now) } label: { Label(store.state.focus.deadline == nil ? "Start" : "Pause", systemImage: store.state.focus.deadline == nil ? "play.fill" : "pause.fill") }.buttonStyle(.borderedProminent).tint(.orange)
                    Button("Reset") { store.state.focus.reset() }.buttonStyle(.bordered)
                    Button("Skip") { store.state.focus.advance(completed: false) }.buttonStyle(.bordered)
                }
                Text("Work and break lengths are adjustable in Settings.\nEach new phase waits for you to start it.").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer()
            ZStack {
                Circle().stroke(.white.opacity(0.08), lineWidth: 6)
                Circle().trim(from: 0, to: max(0, min(1, 1 - store.state.focus.remaining(at: store.now) / store.state.focus.duration))).stroke(.orange, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: 7) {
                    Text(clockText(store.state.focus.remaining(at: store.now))).font(.system(size: 40, weight: .light, design: .rounded)).monospacedDigit()
                    Text(store.state.focus.phase == .work ? "FOCUS" : "BREAK").font(.system(size: 9, weight: .semibold)).tracking(3).foregroundStyle(.secondary)
                }
            }.frame(width: 175, height: 175)
        }.padding(.horizontal, 22)
    }
}

struct DayView: View {
    @ObservedObject var store: Store
    @ObservedObject var calendar: CalendarService
    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 14) {
                Text(store.now, format: .dateTime.weekday(.wide).month(.wide).day()).foregroundStyle(.secondary)
                Text(store.now, style: .time).font(.system(size: 35, weight: .light, design: .rounded))
                ProgressView(value: Day.progress(store.now)).tint(.orange)
                Text("\(Int((1 - Day.progress(store.now)) * 100))% of today is still yours.").foregroundStyle(.secondary)
                Text("\(store.state.todos.filter { $0.completed && $0.deletedAt == nil && $0.completedAt.map { Calendar.current.isDateInToday($0) } == true }.count) tasks completed today").foregroundStyle(.secondary)
            }.frame(width: 235)
            Divider()
            ScrollView { VStack(alignment: .leading, spacing: 12) {
                Text("TODAY").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                ForEach(calendar.events.filter { Calendar.current.isDateInToday($0.date) }) { event in
                    HStack { Circle().fill(Color(nsColor: event.color)).frame(width: 5, height: 5); Text(event.date, style: .time).foregroundStyle(.secondary); Text(event.title).lineLimit(1) }
                }
                ForEach(calendar.reminders.filter { !$0.isCompleted && $0.dueDateComponents?.date.map { Calendar.current.isDateInToday($0) } == true }, id: \.calendarItemIdentifier) { reminder in
                    Label(reminder.title ?? "Reminder", systemImage: "circle").foregroundStyle(.secondary)
                }
                ForEach(store.state.todos.filter { !$0.completed && $0.deletedAt == nil }.prefix(8)) { task in Label(task.title, systemImage: "checklist").lineLimit(1) }
                if !calendar.calendarGranted { Text("Connect Calendar to add events to this timeline.").foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, alignment: .leading) }
        }.padding(8)
    }
}

struct UsageView: View {
    @ObservedObject var store: Store
    var total: Double { store.state.usage.reduce(0) { $0 + $1.seconds } }
    var body: some View {
        if !store.state.preferences.usageEnabled {
            VStack { EmptyState(symbol: "hourglass", title: "Understand your screen time", detail: "Opt in to record active app names and time on this Mac. Tracking pauses after two minutes idle and during sleep."); Button("Enable local tracking") { store.state.preferences.usageEnabled = true }.buttonStyle(.bordered) }
        } else {
            HStack(spacing: 22) {
                VStack(spacing: 12) {
                    Text(durationText(total)).font(.system(size: 38, weight: .light, design: .rounded))
                    Text("ACTIVE TODAY").tracking(2).font(.system(size: 9)).foregroundStyle(.secondary)
                    Text("\(store.state.usage.reduce(0) { $0 + $1.switches }) app switches").foregroundStyle(.secondary)
                }.frame(width: 190)
                Divider()
                ScrollView { LazyVStack(spacing: 10) {
                    ForEach(store.state.usage.sorted { $0.seconds > $1.seconds }) { item in
                        VStack(spacing: 5) { HStack { Text(item.name); Spacer(); Text(durationText(item.seconds)).foregroundStyle(.secondary) }; ProgressView(value: item.seconds, total: max(1, total)).tint(.blue) }
                    }
                    if store.state.usage.isEmpty { Text("Use a few apps to see your day take shape.").foregroundStyle(.secondary).padding() }
                } }
            }
        }
    }
}

struct HealthView: View {
    @ObservedObject var store: Store
    var body: some View {
        HStack(spacing: 25) {
            HStack(spacing: 18) {
                ring("Water", value: Double(store.state.health.water) / Double(store.state.preferences.dailyWaterGoal), text: "\(store.state.health.water)/\(store.state.preferences.dailyWaterGoal)", color: .cyan)
                ring("Breaks", value: Double(store.state.health.breaks) / Double(store.state.preferences.dailyBreakGoal), text: "\(store.state.health.breaks)/\(store.state.preferences.dailyBreakGoal)", color: .pink)
                ring("Mindful", value: Double(store.state.health.mindfulSeconds) / Double(store.state.preferences.dailyMindfulGoal * 60), text: "\(store.state.health.mindfulSeconds / 60)m", color: .green)
            }
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                if let start = store.healthSessionStart {
                    let elapsed = store.now.timeIntervalSince(start)
                    Text(store.healthSessionMindful ? (Int(elapsed) % 10 < 4 ? "Breathe in…" : "Breathe out…") : "Stand, stretch, look away.").font(.system(size: 16, weight: .medium))
                    ProgressView(value: min(60, max(0, elapsed)), total: 60).tint(.green)
                    Text("\(max(0, 60 - Int(elapsed))) seconds").foregroundStyle(.secondary)
                    Button("End session") { store.healthSessionStart = nil }.buttonStyle(.bordered)
                } else {
                    Text("A moment for you.").font(.system(size: 16, weight: .medium))
                    HStack { Button("− Water") { store.state.health.water = max(0, store.state.health.water - 1) }; Button("+ Water") { store.state.health.water += 1 } }.buttonStyle(.bordered)
                    Button("Breathe for one minute") { store.healthSessionMindful = true; store.healthSessionStart = store.now }.buttonStyle(.bordered)
                    Button("Take a movement break") { store.healthSessionMindful = false; store.healthSessionStart = store.now }.buttonStyle(.bordered)
                    Text("Last break \(durationText(store.now.timeIntervalSince(store.state.health.lastBreak))) ago").foregroundStyle(.secondary).font(.system(size: 9))
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(8)
    }
    private func ring(_ title: String, value: Double, text: String, color: Color) -> some View {
        VStack(spacing: 10) {
            ZStack { Circle().stroke(color.opacity(0.15), lineWidth: 6); Circle().trim(from: 0, to: min(1, value)).stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90)); Text(text).font(.system(size: 16, weight: .medium, design: .rounded)) }.frame(width: 79, height: 79)
            Text(title).foregroundStyle(.secondary)
        }
    }
}
