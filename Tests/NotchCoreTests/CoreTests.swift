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
}
