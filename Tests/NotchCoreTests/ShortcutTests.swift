import XCTest
@testable import NotchCore

final class ShortcutTests: XCTestCase {
    func testDisplayUsesAppleOrder() {
        XCTAssertEqual(ShortcutAction.toggle.defaultShortcut?.display, "⌃⌥Space")
        XCTAssertEqual(Shortcut(keyCode: 124, modifiers: Shortcut.command | Shortcut.shift | Shortcut.control | Shortcut.option).display, "⌃⌥⇧⌘→")
        XCTAssertEqual(Shortcut.cleared.display, "Not set")
    }
    func testUsableNeedsARealModifierOrAFunctionKey() {
        XCTAssertFalse(Shortcut(keyCode: 0, modifiers: 0).isUsable)
        XCTAssertFalse(Shortcut(keyCode: 0, modifiers: Shortcut.shift).isUsable, "shift alone would swallow typing")
        XCTAssertTrue(Shortcut(keyCode: 0, modifiers: Shortcut.option).isUsable)
        XCTAssertTrue(Shortcut(keyCode: 111, modifiers: 0).isUsable, "F12")
        XCTAssertFalse(Shortcut.cleared.isUsable)
    }
    func testResolveAppliesDefaultsChoicesAndClears() {
        XCTAssertEqual(ShortcutMap.resolve(nil).count, 1)
        let mine = Shortcut(keyCode: 124, modifiers: Shortcut.control | Shortcut.option)
        let saved = ["nextModule": mine, "toggle": Shortcut.cleared]
        let map = ShortcutMap.resolve(saved)
        XCTAssertEqual(map[.nextModule], mine)
        XCTAssertNil(map[.toggle], "cleared means off, not the default")
    }
    func testConflictNamesTheOtherAction() {
        let toggle = ShortcutAction.toggle.defaultShortcut!
        XCTAssertEqual(ShortcutMap.conflict(toggle, for: .pin, in: nil), .toggle)
        XCTAssertNil(ShortcutMap.conflict(toggle, for: .toggle, in: nil))
    }
}
