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
        filter.seed(["aa"])
        XCTAssertFalse(filter.connect("aa", at: t0.addingTimeInterval(1)))
        XCTAssertFalse(filter.disconnect("aa"), "its connect was never announced")
    }
    func testAFlappingDeviceStaysQuiet() {
        var filter = DeviceAnnouncements()
        XCTAssertTrue(filter.connect("aa", at: t0))
        var announced = 0
        for step in 1...20 {
            let time = t0.addingTimeInterval(Double(step) * 6)
            if filter.disconnect("aa") { announced += 1 }
            if filter.connect("aa", at: time.addingTimeInterval(2)) { announced += 1 }
        }
        XCTAssertEqual(announced, 1, "only the first disconnect after the announced connect is reported")
    }
    func testReconnectAFewMinutesLaterStaysQuiet() {
        var filter = DeviceAnnouncements()
        XCTAssertTrue(filter.connect("aa", at: t0))
        XCTAssertTrue(filter.disconnect("aa"))
        XCTAssertFalse(filter.connect("aa", at: t0.addingTimeInterval(120)))
        XCTAssertFalse(filter.disconnect("aa"), "a silent connect has a silent disconnect")
    }
    func testCooldownRunsFromTheAnnouncementNotTheLatestFlap() {
        var filter = DeviceAnnouncements()
        XCTAssertTrue(filter.connect("aa", at: t0))
        for minute in stride(from: 2.0, to: 15, by: 2) {
            _ = filter.disconnect("aa")
            XCTAssertFalse(filter.connect("aa", at: t0.addingTimeInterval(minute * 60)))
        }
        _ = filter.disconnect("aa")
        XCTAssertTrue(filter.connect("aa", at: t0.addingTimeInterval(DeviceAnnouncements.cooldown)))
        XCTAssertTrue(filter.disconnect("aa"))
    }
    func testDevicesAreTrackedSeparately() {
        var filter = DeviceAnnouncements()
        XCTAssertTrue(filter.connect("aa", at: t0))
        XCTAssertTrue(filter.connect("bb", at: t0.addingTimeInterval(1)))
    }
}

final class PlaybackAnnouncementsTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    func testFirstPlaybackIsAnnouncedOnce() {
        var filter = PlaybackAnnouncements()
        XCTAssertTrue(filter.started("aa", at: t0))
        XCTAssertFalse(filter.started("aa", at: t0.addingTimeInterval(5)), "a duplicate callback")
    }
    func testAlreadyPlayingAtStartIsNeverAnnounced() {
        var filter = PlaybackAnnouncements()
        filter.seed("aa")
        XCTAssertFalse(filter.started("aa", at: t0))
    }
    func testPausesAndDropsStayQuietForHoweverLong() {
        var filter = PlaybackAnnouncements()
        XCTAssertTrue(filter.started("aa", at: t0))
        for step in 1...30 {
            let time = t0.addingTimeInterval(Double(step) * 120)
            filter.stopped("aa", at: time)
            XCTAssertFalse(filter.started("aa", at: time.addingTimeInterval(60)))
        }
    }
    func testPlaybackAfterALongBreakIsAnnouncedAgain() {
        var filter = PlaybackAnnouncements()
        XCTAssertTrue(filter.started("aa", at: t0))
        filter.stopped("aa", at: t0.addingTimeInterval(60))
        filter.stopped("aa", at: t0.addingTimeInterval(900)) // the device going away must not restart the wait
        XCTAssertTrue(filter.started("aa", at: t0.addingTimeInterval(60 + PlaybackAnnouncements.quietPeriod)))
    }
}
