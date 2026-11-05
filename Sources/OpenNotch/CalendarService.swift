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
    var recurring = false
}
struct ReminderList: Identifiable {
    var id: String
    var name: String
    var writable: Bool
}
@MainActor final class CalendarService: ObservableObject {
    /// Today through the next 7 days: the dashboard, collapsed activity and peeks use this.
    @Published var events: [AgendaItem] = []
    /// Events around the week or month shown in Calendar (the month plus a week either side).
    @Published private(set) var browsed: [AgendaItem] = []
    private var browsedMonth: Date?
    @Published var reminders: [EKReminder] = []
    @Published var message = "Connect Calendar and Reminders to see your day."
    @Published var calendarGranted = false
    @Published var remindersGranted = false
    @Published var reminderLists: [ReminderList] = []
    @Published var defaultReminderListID: String?
    private let store = EKEventStore()
    private var refreshInFlight = false
    private var refreshAgain = false
    /// When `refresh` last ran, and for which day and access, so the minute check can skip a full reload.
    private var lastRefresh: (at: Date, day: Date, access: String)?
    init(loadOnInit: Bool = true) {
        guard loadOnInit else { return }
        // A sync often posts several changes in a row; reload once they settle.
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.scheduleChangeRefresh() }
        }
        refresh()
    }
    private func items(from start: Date, to end: Date) -> [AgendaItem] {
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).sorted { $0.startDate < $1.startDate }.map {
            AgendaItem(id: ($0.eventIdentifier ?? UUID().uuidString) + "-\($0.startDate.timeIntervalSince1970)",
                       title: $0.title ?? "Untitled", date: $0.startDate, end: $0.endDate,
                       detail: [$0.location, $0.notes].compactMap { $0 }.joined(separator: " · "),
                       calendarName: $0.calendar.title, color: NSColor(cgColor: $0.calendar.cgColor) ?? .systemBlue,
                       url: $0.url ?? Self.meetingURL(in: [$0.location, $0.notes].compactMap { $0 }.joined(separator: " ")),
                       allDay: $0.isAllDay, recurring: $0.hasRecurrenceRules)
        }
    }
    /// Loads the month containing `day` (plus a week either side, for the week strip and month grid edges).
    /// Paging within the same month doesn't query again.
    func browse(around day: Date) {
        let calendar = Calendar.current
        guard let month = calendar.dateInterval(of: .month, for: day), browsedMonth != month.start || browsed.isEmpty else { return }
        // Remembered even without access, so refresh() loads it right after Calendar is connected.
        browsedMonth = month.start
        guard calendarGranted else { return }
        browsed = items(from: calendar.date(byAdding: .day, value: -7, to: month.start)!, to: calendar.date(byAdding: .day, value: 7, to: month.end)!)
    }
    /// Events for whatever Calendar is showing: the browsed range, plus the upcoming week.
    var shown: [AgendaItem] {
        guard !browsed.isEmpty else { return events }
        let ids = Set(browsed.map(\.id))
        return browsed + events.filter { !ids.contains($0.id) }
    }
    func requestCalendar() async {
        do { _ = try await store.requestFullAccessToEvents(); refresh() }
        catch { message = error.localizedDescription }
    }
    func requestReminders() async {
        do { _ = try await store.requestFullAccessToReminders(); refresh() }
        catch { message = error.localizedDescription }
    }
    private var changeRefresh: DispatchWorkItem?
    private func scheduleChangeRefresh() {
        changeRefresh?.cancel()
        let job = DispatchWorkItem { [weak self] in self?.changeRefresh = nil; self?.refresh() }
        changeRefresh = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: job)
    }
    private static var access: String {
        "\(EKEventStore.authorizationStatus(for: .event).rawValue)-\(EKEventStore.authorizationStatus(for: .reminder).rawValue)"
    }
    /// The once-a-minute check. Edits in Calendar and Reminders arrive through `.EKEventStoreChanged`, so a
    /// full reload is needed only when the day turns over, access changes, or as a safety net every 15 minutes.
    func refreshIfNeeded(now: Date = Date()) {
        if let last = lastRefresh, last.day == Calendar.current.startOfDay(for: now), last.access == Self.access,
           now.timeIntervalSince(last.at) < 15 * 60, now >= last.at { return }
        refresh()
    }
    func refresh() {
        lastRefresh = (Date(), Calendar.current.startOfDay(for: Date()), Self.access)
        calendarGranted = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        remindersGranted = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        reminderLists = remindersGranted ? store.calendars(for: .reminder).map {
            ReminderList(id: $0.calendarIdentifier, name: $0.title, writable: $0.allowsContentModifications)
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } : []
        defaultReminderListID = remindersGranted ? store.defaultCalendarForNewReminders()?.calendarIdentifier : nil
        if calendarGranted {
            let start = Calendar.current.startOfDay(for: Date())
            events = items(from: start, to: Calendar.current.date(byAdding: .day, value: 7, to: start)!)
            if let month = browsedMonth { browsedMonth = nil; browse(around: month) }
        } else { events = []; browsed = [] }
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
        message = calendarGranted || remindersGranted ? "" : "See today's events here. Connect, or enable OpenNotch in System Settings → Privacy & Security."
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
    private static let meetingHosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com"]
    /// Built once: creating a detector per event was most of a calendar refresh.
    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    static func meetingURL(in text: String) -> URL? {
        // A meeting link has to spell out one of these hosts, so text without any of them can't match.
        guard meetingHosts.contains(where: { text.range(of: $0, options: .caseInsensitive) != nil }),
              let detector = linkDetector else { return nil }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.url).first {
            let host = $0.host?.lowercased() ?? ""
            return meetingHosts.contains { host == $0 || host.hasSuffix("." + $0) }
        }
    }
}
