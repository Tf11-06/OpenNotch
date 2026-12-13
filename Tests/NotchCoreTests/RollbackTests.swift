import XCTest
@testable import NotchCore

/// Deferred review items L18 (rollback-safe state) and L20 (poll only while a hover delay counts down).
final class RollbackTests: XCTestCase {
    private func roundTrip(_ edit: (inout [String: Any]) -> Void) throws -> SavedState {
        var state = SavedState()
        state.notes = [Note(title: "Keep me", body: "")]
        state.preferences.dashboardSlots = DashboardWidget.defaultSlots.reversed()
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as! [String: Any]
        edit(&json)
        return try JSONDecoder().decode(SavedState.self, from: JSONSerialization.data(withJSONObject: json))
    }
    private func editPreferences(_ json: inout [String: Any], _ edit: (inout [String: Any]) -> Void) {
        var preferences = json["preferences"] as! [String: Any]; edit(&preferences); json["preferences"] = preferences
    }

    func testUnknownValuesFromANewerBuildAreSkippedNotFatal() throws {
        let state = try roundTrip { json in
            editPreferences(&json) { p in
                p["modules"] = ["dashboard", "lyrics", "media"]
                p["defaultModule"] = "lyrics"
                p["hoverDelay"] = "glacial"
                p["dockModules"] = ["hologram", "notes"]
                p["activityOrder"] = ["media", "teleport"]
            }
            var focus = json["focus"] as! [String: Any]; focus["phase"] = "nap"; json["focus"] = focus
        }
        XCTAssertEqual(state.notes.first?.title, "Keep me")
        XCTAssertEqual(state.preferences.modules, [.dashboard, .media])
        XCTAssertEqual(state.preferences.defaultModule, .dashboard)
        XCTAssertNil(state.preferences.hoverDelay)
        XCTAssertEqual(state.preferences.dockModules, [.notes])
        XCTAssertEqual(state.preferences.activityOrder, [.media])
        XCTAssertEqual(state.focus.phase, .work)
    }

    func testUnknownDashboardSlotKeepsItsPosition() throws {
        let state = try roundTrip { json in
            editPreferences(&json) { p in
                var slots = p["dashboardSlots"] as! [String]; slots[2] = "stocks"; p["dashboardSlots"] = slots
            }
        }
        var expected = Array(DashboardWidget.defaultSlots.reversed())
        expected[2] = DashboardWidget.defaultSlots[2]
        XCTAssertEqual(state.preferences.dashboardSlots, expected)
    }

    func testKnownValuesStillRoundTrip() throws {
        let state = try roundTrip { json in
            editPreferences(&json) { p in p["hoverDelay"] = "long"; p["openAnimation"] = "bouncy" }
        }
        XCTAssertEqual(state.preferences.hoverDelay, .long)
        XCTAssertEqual(state.preferences.openAnimation, .bouncy)
        XCTAssertEqual(state.preferences.dashboardSlots, DashboardWidget.defaultSlots.reversed())
    }

    func testCustomHoverDelayRoundTripsAndOlderSavesHaveNone() throws {
        let saved = try roundTrip { json in
            editPreferences(&json) { p in p["hoverDelay"] = "long"; p["hoverDelaySeconds"] = 0.85 }
        }
        XCTAssertEqual(saved.preferences.hoverDelaySeconds, 0.85)
        XCTAssertEqual(saved.preferences.hoverDelay, .long, "kept for builds without the slider")
        let older = try roundTrip { json in
            editPreferences(&json) { p in p["hoverDelay"] = "short"; p["hoverDelaySeconds"] = nil }
        }
        XCTAssertNil(older.preferences.hoverDelaySeconds)
        XCTAssertEqual(HoverDelay.resolved(custom: older.preferences.hoverDelaySeconds, preset: older.preferences.hoverDelay), 0.07)
    }

    func testHoverIntentReportsTimingOnlyWhileADelayCountsDown() {
        var intent = HoverIntent()
        XCTAssertFalse(intent.timing)
        XCTAssertNil(intent.update(time: 0, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertTrue(intent.timing, "open delay pending")
        XCTAssertEqual(intent.update(time: 1, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false), true)
        XCTAssertFalse(intent.timing)
        XCTAssertNil(intent.update(time: 2, inTrigger: false, inExpandedRegion: true, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertFalse(intent.timing, "resting inside the open notch needs no timer")
        XCTAssertNil(intent.update(time: 3, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertTrue(intent.timing, "close delay pending")
    }
}
