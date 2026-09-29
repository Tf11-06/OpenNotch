import XCTest
@testable import NotchCore

final class DashboardKitTests: XCTestCase {
    func testSafeURLAcceptsWebAndRejectsOthers() {
        XCTAssertEqual(LauncherItem.safeURL("apple.com")?.absoluteString, "https://apple.com")
        XCTAssertEqual(LauncherItem.safeURL("http://localhost:3000/x")?.host, "localhost")
        XCTAssertNotNil(LauncherItem.safeURL("mailto:a@b.co"))
        XCTAssertNotNil(LauncherItem.safeURL("opennotch://module/media"))
        XCTAssertNil(LauncherItem.safeURL("file:///etc/passwd"))
        XCTAssertNil(LauncherItem.safeURL("javascript:alert(1)"))
        XCTAssertNil(LauncherItem.safeURL("   "))
        XCTAssertNil(LauncherItem.safeURL("https://"))
    }
    func testLauncherFallsBackToAppSlotsAndKeepsFour() {
        var prefs = Preferences()
        XCTAssertEqual(prefs.launcherItems4.map(\.value), Preferences.defaultLaunchers)
        prefs.setLauncher(LauncherItem(kind: .shortcut, value: "Morning"), at: 1)
        XCTAssertEqual(prefs.launcherItems4.count, 4)
        XCTAssertEqual(prefs.launcherItems4[1].kind, .shortcut)
        XCTAssertEqual(prefs.launcherItems4[0].value, Preferences.defaultLaunchers[0])
        prefs.setLauncher(LauncherItem(kind: .app, value: "x"), at: 9)   // out of range is ignored
        XCTAssertEqual(prefs.launcherItems4.count, 4)
    }
    func testQuickTogglesAreRepaired() {
        var prefs = Preferences()
        XCTAssertEqual(prefs.quickToggleList, QuickToggle.defaults)
        prefs.quickToggles = [.mute, .mute, .darkMode, .mirror, .shelf, .settings]
        XCTAssertEqual(prefs.quickToggleList, [.mute, .darkMode, .mirror, .shelf])
        prefs.quickToggles = []
        XCTAssertEqual(prefs.quickToggleList, QuickToggle.defaults)
    }
    func testUnknownToggleFromNewerBuildDoesNotBreakDecoding() throws {
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Preferences())) as! [String: Any]
        object["quickToggles"] = ["mute", "hologram"]
        object["launcherActions"] = [["kind": "teleport", "value": "x"]]
        let prefs = try JSONDecoder().decode(Preferences.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(prefs.quickToggles, [.mute])
        XCTAssertEqual(prefs.launcherActions?.count, 1)
    }
    func testQuoteIsStableThroughTheDayAndSteps() {
        let noon = Date(timeIntervalSince1970: 1_790_000_000)
        XCTAssertEqual(Quotes.line(on: noon), Quotes.line(on: noon.addingTimeInterval(3600)))
        XCTAssertNotEqual(Quotes.line(on: noon), Quotes.line(on: noon, offset: 1))
        XCTAssertFalse(Quotes.line(on: noon, offset: -500).isEmpty)
    }
    func testProfileLookupIgnoresCaseAndSpacing() {
        let profiles = [Profile(name: "Work", modules: [.dashboard]), Profile(name: " Deep Focus ", modules: [.pomodoro])]
        XCTAssertEqual(StatePolicy.profile(named: "deep focus", in: profiles)?.modules, [.pomodoro])
        XCTAssertNil(StatePolicy.profile(named: "", in: profiles))
        XCTAssertNil(StatePolicy.profile(named: "Play", in: profiles))
    }
}

final class ModuleOrderTests: XCTestCase {
    func testMoveBeforeTargetAndToEnd() {
        let list: [Module] = [.dashboard, .media, .todo, .notes]
        XCTAssertEqual(StatePolicy.move(list, .notes, before: .media), [.dashboard, .notes, .media, .todo])
        XCTAssertEqual(StatePolicy.move(list, .dashboard, before: nil), [.media, .todo, .notes, .dashboard])
        XCTAssertEqual(StatePolicy.move(list, .media, before: .media), list)
        XCTAssertEqual(StatePolicy.move(list, .weather, before: .media), list)   // hidden module: unchanged
    }
}
