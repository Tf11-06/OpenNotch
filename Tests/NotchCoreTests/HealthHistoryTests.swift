import XCTest
@testable import NotchCore

final class HealthHistoryTests: XCTestCase {
    var calendar = Calendar(identifier: .gregorian)
    let now = Date(timeIntervalSince1970: 1_790_000_000)   // a fixed instant
    func day(_ back: Int, water: Int = 0, breaks: Int = 0, mindful: Int = 0) -> HealthDay {
        var d = HealthDay(day: Day.key(calendar.date(byAdding: .day, value: -back, to: now)!, calendar: calendar))
        d.water = water; d.breaks = breaks; d.mindfulSeconds = mindful
        return d
    }
    func testArchiveSkipsEmptyDaysAndReplacesDuplicates() {
        var history: [HealthDay] = []
        HealthHistory.archive(day(1), into: &history)
        XCTAssertTrue(history.isEmpty)
        HealthHistory.archive(day(1, water: 3), into: &history)
        HealthHistory.archive(day(1, water: 5), into: &history)
        HealthHistory.archive(day(2, water: 1), into: &history)
        XCTAssertEqual(history.map(\.water), [1, 5])   // oldest first, one entry per day
    }
    func testArchiveCapsLength() {
        var history: [HealthDay] = []
        for back in 0..<(HealthHistory.keepDays + 10) { HealthHistory.archive(day(back, water: 1), into: &history) }
        XCTAssertEqual(history.count, HealthHistory.keepDays)
        XCTAssertEqual(history.last?.day, day(0).day)
    }
    func testRecentFillsGapsAndUsesTodayLive() {
        let today = day(0, water: 4)
        let recent = HealthHistory.recent(days: 3, today: today, history: [day(2, water: 7)], now: now, calendar: calendar)
        XCTAssertEqual(recent.map(\.water), [7, 0, 4])
    }
    func testReportTotalsGoalsAndStreak() {
        let days = [day(4, water: 8), day(3, water: 2), day(2, water: 8), day(1, water: 9), day(0, water: 3)]
        let report = HealthHistory.report(days, waterGoal: 8, breakGoal: 4, mindfulGoalMinutes: 10)
        XCTAssertEqual(report.water, 30)
        XCTAssertEqual(report.waterDays, 3)
        XCTAssertEqual(report.waterStreak, 2)          // today unfinished doesn't break it
        XCTAssertEqual(report.bestWaterDay, day(1).day)
    }
    func testStreakBreaksOnAMissedPastDay() {
        let days = [day(2, water: 8), day(1, water: 1), day(0, water: 8)]
        XCTAssertEqual(HealthHistory.report(days, waterGoal: 8, breakGoal: 4, mindfulGoalMinutes: 10).waterStreak, 1)
    }
    func testExports() throws {
        let days = [day(1, water: 2, breaks: 1, mindful: 120)]
        XCTAssertEqual(HealthHistory.csv(days), "date,water_glasses,breaks,mindful_minutes\n\(days[0].day),2,1,2\n")
        let object = try JSONSerialization.jsonObject(with: HealthHistory.json(days)) as? [[String: Any]]
        XCTAssertEqual(object?.first?["mindfulMinutes"] as? Int, 2)
    }
    func testEyeBreakClock() {
        var clock = EyeBreakClock(interval: 20 * 60)
        for _ in 0..<239 { XCTAssertFalse(clock.advance(elapsed: 5, idle: 0)) }
        XCTAssertFalse(clock.advance(elapsed: 5, idle: 0) == false)   // the 240th sample reaches 20 min
        XCTAssertEqual(clock.active, 0)
    }
    func testIdleResetsTheEyeBreakClock() {
        var clock = EyeBreakClock(interval: 600)
        _ = clock.advance(elapsed: 300, idle: 0)
        _ = clock.advance(elapsed: 5, idle: 90)
        XCTAssertEqual(clock.active, 0)
    }
}
