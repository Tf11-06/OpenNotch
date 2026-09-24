import XCTest
@testable import NotchCore

final class InteractionTests: XCTestCase {
    func testPassingThroughTriggerDoesNotOpen() {
        var intent = HoverIntent()
        XCTAssertNil(intent.update(time: 0, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 0.08, inTrigger: false, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 1, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertEqual(intent.update(time: 1.2, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false), true)
    }
    func testCrossingDockBridgeCancelsClose() {
        var intent = HoverIntent()
        XCTAssertNil(intent.update(time: 0, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 0.2, inTrigger: false, inExpandedRegion: true, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 0.6, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertEqual(intent.update(time: 1, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false), false)
    }
    func testMenuAndEditingKeepPanelOpen() {
        var intent = HoverIntent()
        for tick in 0..<20 {
            XCTAssertNil(intent.update(time: Double(tick), inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: true))
        }
        XCTAssertNil(intent.update(time: 20, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertEqual(intent.update(time: 20.5, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false), false)
    }
    func testEscapeSuppressesReopeningUntilPointerLeaves() {
        var intent = HoverIntent(); intent.suppressUntilExit()
        XCTAssertNil(intent.update(time: 0, inTrigger: true, inExpandedRegion: true, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 5, inTrigger: true, inExpandedRegion: true, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 6, inTrigger: false, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 7, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertEqual(intent.update(time: 7.2, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false), true)
    }
    func testHoverCanBeDisabledWithoutDisablingDismissal() {
        var intent = HoverIntent()
        XCTAssertNil(intent.update(time: 0, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: false, holdOpen: false))
        XCTAssertNil(intent.update(time: 10, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: false, holdOpen: false))
        XCTAssertNil(intent.update(time: 11, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: false, holdOpen: false))
        XCTAssertEqual(intent.update(time: 12, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: false, holdOpen: false), false)
    }
    func testPlaybackClockStopsAtTrackEnd() {
        let time = Date()
        let clock = MediaProgress(duration: 180, position: 179, playing: true, sampledAt: time)
        XCTAssertEqual(clock.elapsed(at: time.addingTimeInterval(5)), 180)
    }
    func testPausedPlaybackDoesNotDrift() {
        let time = Date()
        let clock = MediaProgress(duration: 180, position: 50, playing: false, sampledAt: time)
        XCTAssertEqual(clock.elapsed(at: time.addingTimeInterval(500)), 50)
    }
    func testMalformedPlaybackCannotCrashNumericUI() {
        let clock = MediaProgress(duration: .infinity, position: .nan, playing: true, sampledAt: Date())
        XCTAssertEqual(clock.elapsed(at: Date()), 0)
    }
    func testOlderSavedStateKeepsNotesAfterNewOptionalFields() throws {
        var old = SavedState(); old.notes = [Note(title: "Keep this", body: "Existing text")]
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        var preferences = try XCTUnwrap(json["preferences"] as? [String: Any])
        preferences.removeValue(forKey: "weatherPlace"); json["preferences"] = preferences
        let restored = try JSONDecoder().decode(SavedState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(restored.notes.first?.body, "Existing text")
        XCTAssertNil(restored.notes.first?.deletedAt)
        XCTAssertNil(restored.preferences.weatherPlace)
    }
}
