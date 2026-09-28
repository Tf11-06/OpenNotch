import XCTest
@testable import NotchCore

final class SkyStyleTests: XCTestCase {
    func testCodesMapToKinds() {
        XCTAssertEqual(SkyStyle(code: 0, isDay: true).kind, .clear)
        XCTAssertEqual(SkyStyle(code: 2, isDay: true).kind, .partlyCloudy)
        XCTAssertEqual(SkyStyle(code: 45, isDay: true).kind, .fog)
        XCTAssertEqual(SkyStyle(code: 63, isDay: true).kind, .rain)
        XCTAssertEqual(SkyStyle(code: 81, isDay: true).kind, .rain)
        XCTAssertEqual(SkyStyle(code: 75, isDay: true).kind, .snow)
        XCTAssertEqual(SkyStyle(code: 96, isDay: true).kind, .storm)
        XCTAssertEqual(SkyStyle(code: 1234, isDay: true).kind, .cloudy, "unknown codes read as cloudy")
    }
    func testDayNightDetails() {
        XCTAssertTrue(SkyStyle(code: 0, isDay: true).hasSun)
        XCTAssertFalse(SkyStyle(code: 0, isDay: false).hasSun)
        XCTAssertTrue(SkyStyle(code: 0, isDay: false).hasStars)
        XCTAssertFalse(SkyStyle(code: 63, isDay: false).hasStars)
        XCTAssertGreaterThan(SkyStyle(code: 63, isDay: true).streaks, 0)
        XCTAssertGreaterThan(SkyStyle(code: 73, isDay: true).flakes, 0)
    }
    func testEveryStyleHasValidColors() {
        for kind in [0, 2, 3, 45, 61, 71, 95] { for day in [true, false] {
            let g = SkyStyle(code: kind, isDay: day).gradient
            XCTAssertEqual(g.top.count, 3); XCTAssertEqual(g.bottom.count, 3)
            XCTAssertTrue((g.top + g.bottom).allSatisfy { (0...1).contains($0) })
        } }
    }
}
