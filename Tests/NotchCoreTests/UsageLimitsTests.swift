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
    func testParsesClaudeWebUsagePage() throws {
        let json = #"{"five_hour":{"utilization":53.0,"resets_at":"2026-11-15T03:30:00.123456+00:00"},"seven_day":{"utilization":78,"resets_at":"2026-11-16T00:00:00Z"},"seven_day_oauth_apps":null,"seven_day_opus":null,"seven_day_fable":{"utilization":24.0,"resets_at":"2026-11-16T00:00:00Z"},"seven_day_cowork":{"utilization":3,"resets_at":null},"extra_usage":{"is_enabled":true,"monthly_limit":2500,"used_credits":1225.0,"utilization":49.0}}"#
        let usage = try XCTUnwrap(UsageLimits.parseClaudeWeb(usage: Data(json.utf8), recordedAt: now))
        XCTAssertEqual(usage.agent, .claude)
        XCTAssertEqual(usage.fiveHour?.usedPercent, 53)
        XCTAssertNotNil(usage.fiveHour?.resetsAt)
        XCTAssertEqual(usage.weekly?.usedPercent, 78)
        XCTAssertEqual(usage.modelWeekly.map(\.model), ["Fable"], "null windows and non-model windows are skipped")
        XCTAssertEqual(usage.modelWeekly.first?.window.usedPercent, 24)
        XCTAssertEqual(usage.credits?.usedDollars ?? 0, 12.25, accuracy: 0.001)
        XCTAssertEqual(usage.credits?.limitDollars ?? 0, 25, accuracy: 0.001)
        XCTAssertEqual(usage.credits?.percent ?? 0, 49, accuracy: 0.01)
    }
    func testClaudeWebToleratesMissingPartsAndJunk() {
        XCTAssertNil(UsageLimits.parseClaudeWeb(usage: Data("nope".utf8)))
        XCTAssertNil(UsageLimits.parseClaudeWeb(usage: Data(#"{"five_hour":null,"seven_day":null}"#.utf8)), "free plans report no windows")
        XCTAssertNil(UsageLimits.parseClaudeWeb(usage: Data(#"{"five_hour":{"utilization":"high"}}"#.utf8)))
        let off = #"{"five_hour":{"utilization":1},"extra_usage":{"is_enabled":false,"monthly_limit":2500,"used_credits":5}}"#
        let usage = UsageLimits.parseClaudeWeb(usage: Data(off.utf8))
        XCTAssertNil(usage?.credits)
        XCTAssertNil(usage?.fiveHour?.resetsAt)
    }
    func testClaudeOrganizationPicksAChatOrganization() {
        let json = #"[{"uuid":"api-only","capabilities":["api"]},{"uuid":"chat-org","capabilities":["chat","api"]}]"#
        XCTAssertEqual(UsageLimits.parseClaudeOrganizationID(Data(json.utf8)), "chat-org")
        XCTAssertEqual(UsageLimits.parseClaudeOrganizationID(Data(#"[{"uuid":"only"}]"#.utf8)), "only")
        XCTAssertNil(UsageLimits.parseClaudeOrganizationID(Data("[]".utf8)))
        XCTAssertNil(UsageLimits.parseClaudeOrganizationID(Data(#"{"uuid":"x"}"#.utf8)))
    }
    func testSessionKeyOnlyAcceptsAClaudeSessionCookie() {
        let key = "sk-ant-sid01-abcdefghijklmnopqrstuvwxyz0123456789"
        XCTAssertEqual(UsageLimits.claudeSessionKey(fromPasted: key), key)
        XCTAssertEqual(UsageLimits.claudeSessionKey(fromPasted: "  sessionKey=\(key)\n"), key)
        XCTAssertEqual(UsageLimits.claudeSessionKey(fromPasted: "Cookie: foo=1; sessionKey=\(key); other=2"), key)
        XCTAssertEqual(UsageLimits.claudeSessionKey(fromPasted: "\"\(key)\""), key)
        for bad in ["", "hello", "sk-ant-short", "sk-ant-sid01-abc def ghijklmnopqrstuvwxyz", "Bearer \(key)", key + "\r\nX-Evil: 1", "sk-ant-sid01-abcdefghijklmnopqrstuvwxyz;x=1"] {
            XCTAssertNil(UsageLimits.claudeSessionKey(fromPasted: bad), bad)
        }
    }
}
