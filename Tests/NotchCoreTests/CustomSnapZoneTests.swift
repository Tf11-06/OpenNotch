import XCTest
@testable import NotchCore

final class CustomSnapZoneTests: XCTestCase {
    func testDragSnapsToTheGridAndStaysOnScreen() throws {
        let zone = try XCTUnwrap(CustomSnapZone.drawn(from: (0.52, 0.11), to: (1.4, 0.68), name: "Right"))
        XCTAssertEqual(zone.x, 0.5, accuracy: 1e-9); XCTAssertEqual(zone.y, 0.10, accuracy: 1e-9)
        XCTAssertEqual(zone.width, 0.5, accuracy: 1e-9, "clamped to the right edge"); XCTAssertEqual(zone.height, 0.6, accuracy: 1e-9)
        XCTAssertTrue(zone.isValid)
    }
    func testDragDirectionDoesNotMatter() throws {
        let a = try XCTUnwrap(CustomSnapZone.drawn(from: (0.1, 0.1), to: (0.6, 0.9), name: "A"))
        let b = try XCTUnwrap(CustomSnapZone.drawn(from: (0.6, 0.9), to: (0.1, 0.1), name: "A"))
        XCTAssertEqual(a.rect, b.rect)
    }
    func testTinyOrBrokenZonesAreRejected() {
        XCTAssertNil(CustomSnapZone.drawn(from: (0.3, 0.3), to: (0.32, 0.9), name: "sliver"))
        XCTAssertNil(CustomSnapZone.drawn(from: (0.3, 0.3), to: (0.3, 0.3), name: "click"))
        XCTAssertFalse(CustomSnapZone(name: "x", x: 0.8, y: 0, width: 0.5, height: 1).isValid, "runs off the screen")
        XCTAssertFalse(CustomSnapZone(name: "x", x: .nan, y: 0, width: 0.5, height: 1).isValid)
    }
    func testIdsAndNames() {
        let zone = CustomSnapZone(name: "  ", x: 0, y: 0, width: 0.5, height: 0.5)
        XCTAssertTrue(zone.zoneID.hasPrefix("custom-"))
        XCTAssertEqual(zone.displayName, "Custom zone", "a blank name falls back to a default")
    }
}
