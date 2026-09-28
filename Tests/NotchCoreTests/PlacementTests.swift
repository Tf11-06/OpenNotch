import XCTest
@testable import NotchCore

final class PlacementTests: XCTestCase {
    func testPillWidthIsClamped() {
        XCTAssertEqual(NotchPlacement.pillWidth(nil), 180)
        XCTAssertEqual(NotchPlacement.pillWidth(10), 120)
        XCTAssertEqual(NotchPlacement.pillWidth(999), 260)
        XCTAssertEqual(NotchPlacement.pillWidth(.nan), 180)
    }
    func testOffsetKeepsTheOpenNotchOnScreen() {
        let room = NotchPlacement.maxOffset(screenWidth: 1920)
        XCTAssertEqual(room, (1920 - 1120) / 2)
        XCTAssertEqual(NotchPlacement.offsetX(9999, screenWidth: 1920), room)
        XCTAssertEqual(NotchPlacement.offsetX(-9999, screenWidth: 1920), -room)
        XCTAssertEqual(NotchPlacement.offsetX(50, screenWidth: 1920), 50)
        XCTAssertEqual(NotchPlacement.offsetX(50, screenWidth: 1000), 0, "a narrow display has no room to nudge")
        XCTAssertEqual(NotchPlacement.offsetX(nil, screenWidth: 1920), 0)
    }
}
