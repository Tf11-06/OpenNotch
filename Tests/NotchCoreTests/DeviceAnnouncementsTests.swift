import XCTest
@testable import NotchCore

final class DeviceAnnouncementsTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    func testFirstConnectIsAnnouncedOnce() {
        var filter = DeviceAnnouncements()
        XCTAssertTrue(filter.connect("aa", at: t0))
        XCTAssertFalse(filter.connect("aa", at: t0.addingTimeInterval(5)), "a duplicate callback while connected")
    }
    func testAlreadyConnectedDevicesAtStartAreNeverAnnounced() {
        var filter = DeviceAnnouncements()
        filter.seed(["aa"], at: t0)
        XCTAssertFalse(filter.connect("aa", at: t0.addingTimeInterval(1)))
    }
    func testAFlappingDeviceStaysQuiet() {
        var filter = DeviceAnnouncements()
        XCTAssertTrue(filter.connect("aa", at: t0))
        var announced = 0
        for step in 1...20 {
            let time = t0.addingTimeInterval(Double(step) * 6)
            if filter.disconnect("aa", at: time) { announced += 1 }
            if filter.connect("aa", at: time.addingTimeInterval(2)) { announced += 1 }
        }
        XCTAssertEqual(announced, 1, "only the first disconnect after the announced connect is reported")
    }
    func testReconnectAfterQuietPeriodIsAnnouncedAgain() {
        var filter = DeviceAnnouncements()
        XCTAssertTrue(filter.connect("aa", at: t0))
        XCTAssertTrue(filter.disconnect("aa", at: t0.addingTimeInterval(600)))
        XCTAssertTrue(filter.connect("aa", at: t0.addingTimeInterval(700)))
    }
    func testDevicesAreTrackedSeparately() {
        var filter = DeviceAnnouncements()
        XCTAssertTrue(filter.connect("aa", at: t0))
        XCTAssertTrue(filter.connect("bb", at: t0.addingTimeInterval(1)))
    }
}
