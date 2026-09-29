import XCTest
@testable import NotchCore

final class EventCountdownTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 10_000)
    func at(_ minutes: Double, length: Double = 60) -> EventCountdown {
        EventCountdown.state(start: start, end: start.addingTimeInterval(length * 60), at: start.addingTimeInterval(minutes * 60))
    }
    func testBeforeStart() { XCTAssertEqual(at(-10), .startsIn(minutes: 10)); XCTAssertEqual(at(-0.5), .startsIn(minutes: 0)) }
    func testNowForFirstFiveMinutes() { XCTAssertEqual(at(0), .now); XCTAssertEqual(at(4.9), .now) }
    func testThenMinutesLeft() {
        XCTAssertEqual(at(5), .left(minutes: 55)); XCTAssertEqual(at(30.5), .left(minutes: 30)); XCTAssertEqual(at(59.9), .left(minutes: 1))
    }
    func testShortEventStaysNow() { XCTAssertEqual(at(2, length: 3), .now) }
}
