import AppKit
import EventKit
import Combine

struct AgendaItem: Identifiable {
    var id: String
    var title: String
    var date: Date
    var end: Date
    var detail: String
    var calendarName: String
    var color: NSColor
    var url: URL?
    var allDay: Bool
}
struct ReminderList: Identifiable {
    var id: String
    var name: String
    var writable: Bool
}
@MainActor final class CalendarService: ObservableObject {
    @Published var events: [AgendaItem] = []
    @Published var reminders: [EKReminder] = []
    @Published var message = "Connect Calendar and Reminders to see your day."
    @Published var calendarGranted = false
    @Published var remindersGranted = false
    @Published var reminderLists: [ReminderList] = []
    @Published var defaultReminderListID: String?
    private let store = EKEventStore()
    private var refreshInFlight = false
    private var refreshAgain = false
    init(loadOnInit: Bool = true) {
        guard loadOnInit else { return }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }
    func requestCalendar() async {
        do { _ = try await store.requestFullAccessToEvents(); refresh() }
        catch { message = error.localizedDescription }
    }
    func requestReminders() async {
        do { _ = try await store.requestFullAccessToReminders(); refresh() }
        catch { message = error.localizedDescription }
    }
    func refresh() {
        calendarGranted = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        remindersGranted = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        reminderLists = remindersGranted ? store.calendars(for: .reminder).map {
            ReminderList(id: $0.calendarIdentifier, name: $0.title, writable: $0.allowsContentModifications)
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } : []
        defaultReminderListID = remindersGranted ? store.defaultCalendarForNewReminders()?.calendarIdentifier : nil
        if calendarGranted {
            let start = Calendar.current.startOfDay(for: Date())
            let end = Calendar.current.date(byAdding: .day, value: 7, to: start)!
            let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
            events = store.events(matching: predicate).sorted { $0.startDate < $1.startDate }.map {
                AgendaItem(id: ($0.eventIdentifier ?? UUID().uuidString) + "-\($0.startDate.timeIntervalSince1970)",
                           title: $0.title ?? "Untitled", date: $0.startDate, end: $0.endDate,
                           detail: [$0.location, $0.notes].compactMap { $0 }.joined(separator: " · "),
                           calendarName: $0.calendar.title, color: NSColor(cgColor: $0.calendar.cgColor) ?? .systemBlue,
                           url: $0.url ?? Self.meetingURL(in: [$0.location, $0.notes].compactMap { $0 }.joined(separator: " ")),
                           allDay: $0.isAllDay)
            }
        } else { events = [] }
        if remindersGranted && !refreshInFlight {
            refreshInFlight = true
            store.fetchReminders(matching: store.predicateForReminders(in: nil)) { [weak self] items in
                Task { @MainActor in
                    guard let self else { return }
                    self.reminders = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess ? (items ?? []) : []
                    self.refreshInFlight = false
                    if self.refreshAgain { self.refreshAgain = false; self.refresh() }
                }
            }
        } else if remindersGranted && refreshInFlight { refreshAgain = true
        } else if !remindersGranted { reminders = [] }
        message = calendarGranted || remindersGranted ? "" : "Access is off. Connect below, or enable OpenNotch in System Settings → Privacy & Security."
    }
    func complete(_ reminder: EKReminder) {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess, reminder.calendar.allowsContentModifications else {
            message = "This list is read-only or Reminders access is off."; return
        }
        let original = reminder.isCompleted
        reminder.isCompleted.toggle()
        do { try store.save(reminder, commit: true); refresh() }
        catch { reminder.isCompleted = original; message = error.localizedDescription }
    }
    func canAddReminder(to listID: String) -> Bool {
        let id = listID.isEmpty ? defaultReminderListID : listID
        return remindersGranted && reminderLists.contains { $0.id == id && $0.writable }
    }
    @discardableResult func addReminder(_ title: String, listID: String = "", dueDate: Date? = nil) -> Bool {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            message = "Enable Reminders access before adding a task."; return false
        }
        let chosen = listID.isEmpty ? store.defaultCalendarForNewReminders() : store.calendar(withIdentifier: listID)
        guard let calendar = chosen, calendar.allowsContentModifications else {
            message = "Enable Reminders access and choose a default list in Reminders."; return false
        }
        let reminder = EKReminder(eventStore: store); reminder.calendar = calendar; reminder.title = title
        if let dueDate { reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day], from: dueDate) }
        do { try store.save(reminder, commit: true); refresh(); return true }
        catch { message = error.localizedDescription; return false }
    }
    static func meetingURL(in text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.url).first {
            let host = $0.host?.lowercased() ?? ""
            return ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com"].contains { host == $0 || host.hasSuffix("." + $0) }
        }
    }
}
