import XCTest
@testable import NotchCore

final class NotificationFeedTests: XCTestCase {
    func testParsesTitleSubtitleAndBody() {
        let b = NotificationBanner.parse(description: "Mail, Ann Lee, Lunch?, Are you free at noon, or later?", texts: ["Ann Lee", "Lunch?", "Are you free at noon, or later?"])
        XCTAssertEqual(b?.app, "Mail"); XCTAssertEqual(b?.title, "Ann Lee")
        XCTAssertEqual(b?.body, "Lunch? · Are you free at noon, or later?")
    }
    func testAppNameWithCommaAndTitleOnly() {
        XCTAssertEqual(NotificationBanner.parse(description: "Notes, Reminder", texts: ["Reminder"])?.app, "Notes")
        XCTAssertEqual(NotificationBanner.parse(description: "Fitness", texts: [])?.app, "Fitness")
    }
    func testFallsBackToFirstCommaWhenTextsDontMatch() {
        XCTAssertEqual(NotificationBanner.parse(description: "Slack, #general, hi", texts: ["different"])?.app, "Slack")
        XCTAssertNil(NotificationBanner.parse(description: "  ", texts: ["x"]))
    }
    func testFeedDedupesFiltersAndBounds() {
        var feed = NotificationFeed()
        let t = Date(timeIntervalSince1970: 1000)
        XCTAssertNotNil(feed.add(NotificationBanner(app: "Mail", title: "a", body: "b", date: t), hiddenApps: []))
        XCTAssertNil(feed.add(NotificationBanner(app: "Mail", title: "a", body: "b", date: t.addingTimeInterval(3)), hiddenApps: []))   // re-announced
        XCTAssertNotNil(feed.add(NotificationBanner(app: "Mail", title: "a", body: "b", date: t.addingTimeInterval(60)), hiddenApps: []))   // genuinely again
        XCTAssertNil(feed.add(NotificationBanner(app: "Slack", title: "x", body: "y", date: t), hiddenApps: ["Slack"]))
        for i in 0..<60 { feed.add(NotificationBanner(app: "A", title: "\(i)", body: "", date: t.addingTimeInterval(Double(100 + i * 20))), hiddenApps: []) }
        XCTAssertEqual(feed.items.count, NotificationFeed.capacity)
        XCTAssertEqual(feed.items.first?.title, "59")
    }
    func testAppsListsMostRecentFirst() {
        var feed = NotificationFeed()
        feed.add(NotificationBanner(app: "A", title: "1", body: ""), hiddenApps: [])
        feed.add(NotificationBanner(app: "B", title: "2", body: ""), hiddenApps: [])
        feed.add(NotificationBanner(app: "A", title: "3", body: ""), hiddenApps: [])
        XCTAssertEqual(feed.apps, ["A", "B"])
    }
    func testRememberedAppsAreBoundedAndOffAppsStayListed() {
        XCTAssertEqual(NotificationApps.remember("B", in: ["A", "B", "C"]), ["B", "A", "C"])
        XCTAssertEqual(NotificationApps.remember("Z", in: ["A"], limit: 1), ["Z"])
        XCTAssertEqual(NotificationApps.listed(hidden: ["X", "A"], seen: ["A", "B"]), ["A", "B", "X"])
    }
}
