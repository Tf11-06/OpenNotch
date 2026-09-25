import XCTest
@testable import NotchCore

final class CoreTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    func testTimerPauseSurvivesSleepAndSerialization() throws {
        var timer = FocusTimer()
        timer.toggle(at: now)
        timer.toggle(at: now.addingTimeInterval(90))
        XCTAssertEqual(timer.remaining(at: now.addingTimeInterval(86_400)), 1410)
        var restored = try JSONDecoder().decode(FocusTimer.self, from: JSONEncoder().encode(timer))
        restored.toggle(at: now.addingTimeInterval(86_400))
        XCTAssertEqual(restored.remaining(at: now.addingTimeInterval(86_460)), 1350)
    }
    func testOverdueCompletesExactlyOnceWithoutSkippingFuturePhases() {
        var timer = FocusTimer(); timer.toggle(at: now)
        XCTAssertTrue(timer.finishIfDue(at: now.addingTimeInterval(7200)))
        XCTAssertFalse(timer.finishIfDue(at: now.addingTimeInterval(7201)))
        XCTAssertEqual(timer.phase, .shortBreak)
        XCTAssertEqual(timer.completedSessions, 1)
        XCTAssertEqual(timer.remaining(at: now), 300)
    }
    func testLongBreakAfterFourWorkSessions() {
        var timer = FocusTimer()
        for _ in 0..<3 { timer.advance(); timer.advance() }
        timer.advance()
        XCTAssertEqual(timer.phase, .longBreak)
    }
    func testDayProgressRespectsDST() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        let date = cal.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12))!
        XCTAssertEqual(Day.progress(date, calendar: cal), 11.0 / 23.0, accuracy: 0.0001)
    }
    func testRunningDurationDoesNotChangeWhenPreferencesChange() {
        var timer = FocusTimer(); timer.toggle(at: now)
        timer.workMinutes = 50
        XCTAssertEqual(timer.duration, 1500)
        timer.reset()
        XCTAssertEqual(timer.duration, 3000)
    }
    func testSkippingDoesNotAwardCompletedSession() {
        var timer = FocusTimer(); timer.advance(completed: false)
        XCTAssertEqual(timer.completedSessions, 0)
        XCTAssertEqual(timer.phase, .shortBreak)
    }
    func testStateRoundTripKeepsTrashAndBookmarks() throws {
        var state = SavedState()
        var todo = Todo(title: "Example"); todo.deletedAt = now
        state.todos = [todo]; state.shelf = [ShelfItem(bookmark: Data([1, 2, 3]), name: "Example")]
        let loaded = try JSONDecoder().decode(SavedState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(loaded.todos, state.todos)
        XCTAssertEqual(loaded.shelf.first?.bookmark, Data([1, 2, 3]))
    }
    func testTaskDateFilters() {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 9, day: 24, hour: 20))!
        let earlierToday = now.addingTimeInterval(-3600), laterToday = now.addingTimeInterval(3000)
        let tomorrow = now.addingTimeInterval(86_400), yesterday = now.addingTimeInterval(-86_400)
        func match(_ filter: TaskDateFilter, _ due: Date?, done: Bool = false) -> Bool { filter.matches(due: due, done: done, now: now, calendar: calendar) }
        XCTAssertTrue(match(.day, earlierToday)); XCTAssertTrue(match(.day, laterToday)); XCTAssertFalse(match(.day, tomorrow))
        XCTAssertTrue(match(.overdue, yesterday)); XCTAssertTrue(match(.overdue, earlierToday))
        XCTAssertFalse(match(.overdue, yesterday, done: true)); XCTAssertFalse(match(.overdue, laterToday))
        XCTAssertTrue(match(.upcoming, tomorrow)); XCTAssertFalse(match(.upcoming, laterToday))
        XCTAssertTrue(match(.noDate, nil)); XCTAssertFalse(match(.noDate, tomorrow))
        XCTAssertTrue(match(.all, nil)); XCTAssertTrue(match(.all, yesterday, done: true))
    }
    func testTodoWithoutDueDecodesFromOlderSave() throws {
        let old = #"{"id":"6F1C4A2E-0000-4000-8000-000000000001","title":"Old task","completed":false}"#
        let todo = try JSONDecoder().decode(Todo.self, from: Data(old.utf8))
        XCTAssertNil(todo.due); XCTAssertEqual(todo.title, "Old task")
    }
    func testFocusPhaseOrderRepairsAndMoves() {
        var preferences = Preferences()
        XCTAssertEqual(preferences.focusPhases, [.work, .shortBreak, .longBreak])
        preferences.focusOrder = [.longBreak, .longBreak]
        XCTAssertEqual(preferences.focusPhases, [.longBreak, .work, .shortBreak])
        preferences.moveFocusPhase(.shortBreak, by: -5)
        XCTAssertEqual(preferences.focusPhases, [.shortBreak, .longBreak, .work])
    }
}
