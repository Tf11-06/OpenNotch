import XCTest
@testable import NotchCore

/// Regression tests added from the pre-merge review.
final class ReviewRegressionTests: XCTestCase {
    func testCollapseClearsAwaitingPointer() {
        var intent = HoverIntent()
        intent.openedWithoutPointer()
        // Collapsed some other way (e.g. click outside): the keyboard-open state must not linger.
        XCTAssertNil(intent.update(time: 0, inTrigger: false, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false))
        // Reopened by hover, then the pointer leaves: it closes after the normal delay.
        XCTAssertNil(intent.update(time: 1, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertEqual(intent.update(time: 1.4, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false), false)
    }

    func testNewPreferenceFieldsRoundTrip() throws {
        var state = SavedState()
        state.preferences.modules = [.dashboard, .agents]
        state.preferences.activityOrder = [.timer, .media]
        state.preferences.dropTiles = [.zip]
        state.preferences.deactivation = .clickOutside
        state.preferences.accent = "amber"
        state.preferences.peeksEnabled = false
        state.preferences.agentOpenInApp = false
        let back = try JSONDecoder().decode(SavedState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(back.preferences.modules, [.dashboard, .agents])
        XCTAssertEqual(back.preferences.activityOrder, [.timer, .media])
        XCTAssertEqual(back.preferences.dropTiles, [.zip])
        XCTAssertEqual(back.preferences.deactivation, .clickOutside)
        XCTAssertEqual(back.preferences.accent, "amber")
        XCTAssertEqual(back.preferences.peeksEnabled, false)
        XCTAssertEqual(back.preferences.agentOpenInApp, false)
    }

    func testOlderStateWithoutNewFieldsStillDecodes() throws {
        // Written by a build that predates the new optional preferences.
        let minimal = try JSONEncoder().encode(SavedState())
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: minimal) as? [String: Any])
        var prefs = try XCTUnwrap(object["preferences"] as? [String: Any])
        for key in ["accent", "peeksEnabled", "agentOpenInApp", "activityOrder", "dropTiles", "deactivation"] { prefs.removeValue(forKey: key) }
        object["preferences"] = prefs
        let decoded = try JSONDecoder().decode(SavedState.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(decoded.preferences.accent)
    }

    func testUpcomingAndOverdueBoundaries() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        // Daylight saving ends on Nov 1, 2026 in New York.
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 12)))
        let midnight = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)))
        XCTAssertTrue(TaskDateFilter.upcoming.matches(due: midnight, done: false, now: now, calendar: calendar))
        XCTAssertFalse(TaskDateFilter.upcoming.matches(due: midnight.addingTimeInterval(-1), done: false, now: now, calendar: calendar))
        XCTAssertTrue(TaskDateFilter.day.matches(due: midnight.addingTimeInterval(-1), done: false, now: now, calendar: calendar))
        XCTAssertFalse(TaskDateFilter.overdue.matches(due: now.addingTimeInterval(60), done: false, now: now, calendar: calendar))
    }
}
