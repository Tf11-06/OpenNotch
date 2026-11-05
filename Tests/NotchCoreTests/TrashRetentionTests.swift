import XCTest
@testable import NotchCore

final class TrashRetentionTests: XCTestCase {
    let trashed = Date(timeIntervalSince1970: 1_000_000)
    func after(days: Double) -> Date { trashed.addingTimeInterval(days * 86400) }

    func testLiveItemsNeverExpire() { XCTAssertFalse(TrashRetention.isExpired(deletedAt: nil, now: .distantFuture)) }
    func testExpiresAfterThirtyDays() {
        XCTAssertFalse(TrashRetention.isExpired(deletedAt: trashed, now: after(days: 29.9)))
        XCTAssertTrue(TrashRetention.isExpired(deletedAt: trashed, now: after(days: 30)))
        XCTAssertTrue(TrashRetention.isExpired(deletedAt: trashed, now: after(days: 45)))
    }
    func testDaysLeftCountsDown() {
        XCTAssertEqual(TrashRetention.daysLeft(deletedAt: trashed, now: trashed), 30)
        XCTAssertEqual(TrashRetention.daysLeft(deletedAt: trashed, now: after(days: 0.5)), 30)
        XCTAssertEqual(TrashRetention.daysLeft(deletedAt: trashed, now: after(days: 10)), 20)
        XCTAssertEqual(TrashRetention.daysLeft(deletedAt: trashed, now: after(days: 29.9)), 1)
        XCTAssertEqual(TrashRetention.daysLeft(deletedAt: trashed, now: after(days: 31)), 0)
    }
}
