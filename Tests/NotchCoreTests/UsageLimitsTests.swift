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
    func testCodexHasALocalSource() { XCTAssertTrue(UsageLimits.hasLocalSource(.codex)) }
    func testOnlyCodexAndClaudeHaveLocalSources() {
        XCTAssertTrue(UsageLimits.hasLocalSource(.claude))
        XCTAssertFalse(UsageLimits.hasLocalSource(.cursor))
    }
    func testParsesClaudeStatusLine() throws {
        let json = #"{"model":{"id":"x"},"rate_limits":{"five_hour":{"used_percentage":23.5,"resets_at":1700003600},"seven_day":{"used_percentage":41.2,"resets_at":1700400000}}}"#
        let usage = try XCTUnwrap(UsageLimits.parseClaude(statusLine: Data(json.utf8), recordedAt: now))
        XCTAssertEqual(usage.agent, .claude)
        XCTAssertEqual(usage.fiveHour?.usedPercent, 23.5)
        XCTAssertEqual(usage.weekly?.windowMinutes, 10080)
        XCTAssertEqual(usage.weekly?.resetsAt, Date(timeIntervalSince1970: 1_700_400_000))
        XCTAssertNil(UsageLimits.parseClaude(statusLine: Data(#"{"model":{}}"#.utf8)))
        XCTAssertNil(UsageLimits.parseClaude(statusLine: Data("nope".utf8)))
        let onlyWeek = #"{"rate_limits":{"seven_day":{"used_percentage":5,"resets_at":1700400000}}}"#
        XCTAssertNil(UsageLimits.parseClaude(statusLine: Data(onlyWeek.utf8))?.fiveHour)
    }
    func testStatusLineInstallKeepsAndRestoresTheUsersOwn() {
        let mine: [String: Any] = ["type": "command", "command": "~/bin/line.sh", "padding": 2]
        let settings: [String: Any] = ["statusLine": mine, "model": "x"]
        XCTAssertEqual(StatusLineConfig.previous(in: settings)?["command"] as? String, "~/bin/line.sh")
        let installed = StatusLineConfig.install(into: settings, executable: "/Apps/OpenNotch.app/Contents/MacOS/OpenNotch")
        XCTAssertTrue(StatusLineConfig.isOurs(installed["statusLine"]))
        XCTAssertNil(StatusLineConfig.previous(in: installed))
        XCTAssertEqual((installed["statusLine"] as? [String: Any])?["padding"] as? Int, 2)
        let restored = StatusLineConfig.remove(from: installed, restoring: StatusLineConfig.previous(in: settings))
        XCTAssertEqual((restored["statusLine"] as? [String: Any])?["command"] as? String, "~/bin/line.sh")
        XCTAssertNil(StatusLineConfig.remove(from: StatusLineConfig.install(into: ["a": 1], executable: "/x/OpenNotch"), restoring: nil)["statusLine"])
        // Someone else's status line is never removed.
        XCTAssertNotNil(StatusLineConfig.remove(from: settings, restoring: nil)["statusLine"])
    }
    func testParsesCodexAppServerResponse() throws {
        let json = #"{"id":2,"result":{"accountId":"secret","rateLimits":{"limitId":"codex","primary":{"usedPercent":12,"windowDurationMins":300,"resetsAt":1700003600},"secondary":{"usedPercent":34,"windowDurationMins":10080,"resetsAt":1700400000}},"rateLimitsByLimitId":{"codex":{"limitId":"codex","primary":{"usedPercent":13,"windowDurationMins":300,"resetsAt":1700003700},"secondary":{"usedPercent":35,"windowDurationMins":10080,"resetsAt":null}}}}}"#
        let usage = try XCTUnwrap(UsageLimits.parseCodex(rateLimitsResponse: Data(json.utf8), recordedAt: now))
        XCTAssertEqual(usage.agent, .codex)
        XCTAssertEqual(usage.fiveHour?.usedPercent, 13, "the codex bucket wins over the single-bucket view")
        XCTAssertEqual(usage.fiveHour?.resetsAt, Date(timeIntervalSince1970: 1_700_003_700))
        XCTAssertEqual(usage.weekly?.usedPercent, 35)
        XCTAssertNil(usage.weekly?.resetsAt)
    }
    func testCodexAppServerFallsBackToSingleBucketAndOrdersByDuration() throws {
        let json = #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":50,"windowDurationMins":10080},"secondary":{"usedPercent":7,"windowDurationMins":300}}}}"#
        let usage = try XCTUnwrap(UsageLimits.parseCodex(rateLimitsResponse: Data(json.utf8), recordedAt: now))
        XCTAssertEqual(usage.fiveHour?.usedPercent, 7)
        XCTAssertEqual(usage.weekly?.usedPercent, 50)
    }
    func testCodexAppServerErrorsAndJunkGiveNil() {
        for json in [#"{"id":2,"error":{"code":-32601,"message":"no"}}"#, #"{"id":2,"result":{}}"#, #"{"id":2,"result":{"rateLimits":{"primary":null}}}"#, "nope", #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":1}}}}"#] {
            XCTAssertNil(UsageLimits.parseCodex(rateLimitsResponse: Data(json.utf8)), json)
        }
    }
}
