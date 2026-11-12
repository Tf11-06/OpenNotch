import XCTest
@testable import NotchCore

final class UsageLimitsTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    func line(_ primary: Int, _ secondary: Int, ts: String = "2023-11-14T22:13:20.000Z") -> String {
        #"{"timestamp":"\#(ts)","type":"event_msg","payload":{"type":"token_count","info":null,"rate_limits":{"primary":{"used_percent":\#(primary).5,"window_minutes":300,"resets_at":1700003600},"secondary":{"used_percent":\#(secondary).0,"window_minutes":10080,"resets_in_seconds":86400}}}}"#
    }
    func testParsesNewestEventAndBothWindows() throws {
        let text = [line(10, 20), #"{"type":"event_msg","payload":{"type":"agent_message"}}"#, line(40, 55)].joined(separator: "\n")
        let usage = try XCTUnwrap(UsageLimits.parseCodex(rollout: text))
        XCTAssertEqual(usage.fiveHour?.usedPercent, 40.5)
        XCTAssertEqual(usage.weekly?.usedPercent, 55)
        XCTAssertEqual(usage.fiveHour?.resetsAt, Date(timeIntervalSince1970: 1_700_003_600))
        XCTAssertEqual(usage.weekly?.resetsAt, usage.recordedAt.addingTimeInterval(86_400))
    }
    func testNoRateLimitsGivesNil() {
        XCTAssertNil(UsageLimits.parseCodex(rollout: #"{"type":"event_msg","payload":{"type":"token_count","info":null}}"#))
        XCTAssertNil(UsageLimits.parseCodex(rollout: "garbage\n\n"))
    }
    func testStaleAndClamp() {
        let window = UsageWindow(usedPercent: 140, windowMinutes: 300, resetsAt: now.addingTimeInterval(-1))
        XCTAssertEqual(window.clamped, 100)
        XCTAssertTrue(window.isStale(at: now))
        XCTAssertFalse(UsageWindow(usedPercent: 1, windowMinutes: 300, resetsAt: nil).isStale(at: now))
    }
    func testResetText() {
        XCTAssertEqual(UsageLimits.resetText(now.addingTimeInterval(125 * 60), now: now), "2h 5m")
        XCTAssertEqual(UsageLimits.resetText(now.addingTimeInterval(30), now: now), "1m")
        XCTAssertEqual(UsageLimits.resetText(now.addingTimeInterval(100 * 3600), now: now), "4d 4h")
        XCTAssertEqual(UsageLimits.resetText(now.addingTimeInterval(-5), now: now), "now")
        XCTAssertNil(UsageLimits.resetText(nil, now: now))
    }
    func testOnlyCodexHasLocalSource() {
        XCTAssertTrue(UsageLimits.hasLocalSource(.codex))
        XCTAssertFalse(UsageLimits.hasLocalSource(.claude))
    }
}
