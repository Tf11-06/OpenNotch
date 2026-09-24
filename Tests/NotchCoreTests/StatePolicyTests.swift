import XCTest
@testable import NotchCore

final class StatePolicyTests: XCTestCase {
    func testDisabledDefaultAndDuplicatesAreRecovered() {
        var state = SavedState()
        state.preferences.modules = [.notes, .notes, .shelf]
        state.preferences.defaultModule = .media
        StatePolicy.normalize(&state)
        XCTAssertEqual(state.preferences.modules, [.notes, .shelf])
        XCTAssertEqual(state.preferences.defaultModule, .notes)
    }
    func testEmptyLayoutHasUsableFallbackWithoutDroppingNotes() {
        var state = SavedState(); state.preferences.modules = []
        state.notes = [Note(title: "Keep me", body: "Local data")]
        StatePolicy.normalize(&state)
        XCTAssertEqual(state.preferences.modules, [.dashboard])
        XCTAssertEqual(state.notes.first?.body, "Local data")
    }
    func testScheduleWrapsAcrossMidnightAndIgnoresManualProfiles() {
        let work = Profile(name: "Work", modules: [.notes], startHour: 9)
        let evening = Profile(name: "Evening", modules: [.media], startHour: 18)
        let manual = Profile(name: "Manual", modules: [.shelf])
        XCTAssertEqual(StatePolicy.scheduledProfile([work, manual, evening], hour: 8)?.id, evening.id)
        XCTAssertEqual(StatePolicy.scheduledProfile([work, manual, evening], hour: 9)?.id, work.id)
        XCTAssertEqual(StatePolicy.scheduledProfile([work, manual, evening], hour: 18)?.id, evening.id)
        XCTAssertNil(StatePolicy.scheduledProfile([manual], hour: 12))
    }
    func testSameHourUsesTheLastConfiguredProfile() {
        let first = Profile(name: "First", modules: [.notes], startHour: 9)
        let second = Profile(name: "Second", modules: [.shelf], startHour: 9)
        XCTAssertEqual(StatePolicy.scheduledProfile([first, second], hour: 9)?.id, second.id)
    }
    func testOlderPreferencesDecodeWithNewDefaults() throws {
        let state = SavedState()
        let restored = try JSONDecoder().decode(SavedState.self, from: JSONEncoder().encode(state))
        XCTAssertNil(restored.preferences.launcherBundleIDs)
        XCTAssertEqual(restored.preferences.launchers.count, 4)
        XCTAssertEqual(restored.preferences.dailyWaterGoal, 8)
        XCTAssertEqual(restored.preferences.dailyMindfulGoal, 5)
    }
    func testInvalidSavedPreferencesCannotBreakGeometryOrDivideByZero() {
        var state = SavedState()
        state.preferences.width = .nan
        state.preferences.waterGoal = 0
        state.preferences.mindfulGoalMinutes = -1
        state.preferences.launcherBundleIDs = ["com.apple.Music"]
        state.preferences.profiles = [Profile(name: "Broken hour", modules: [], startHour: 30)]
        StatePolicy.normalize(&state)
        XCTAssertEqual(state.preferences.width, 940)
        XCTAssertEqual(state.preferences.dailyWaterGoal, 1)
        XCTAssertEqual(state.preferences.dailyMindfulGoal, 1)
        XCTAssertEqual(state.preferences.launchers.count, 4)
        XCTAssertNil(state.preferences.profiles[0].startHour)
        XCTAssertEqual(state.preferences.profiles[0].modules, [.dashboard])
    }
}
