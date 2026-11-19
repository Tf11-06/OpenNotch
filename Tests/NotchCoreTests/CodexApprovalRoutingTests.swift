import XCTest
@testable import NotchCore

final class CodexApprovalRoutingTests: XCTestCase {
    private func state(thread: String? = nil, reviewer: String? = nil, mode: String? = nil) -> Data {
        var owner: [String: Any] = [:]
        if let thread, let reviewer {
            owner["heartbeat-thread-permissions-by-id"] = [thread: ["approvalPolicy": "on-request", "approvalsReviewer": reviewer]]
        }
        if let mode { owner["agent-mode-by-host-id"] = ["local": mode] }
        return try! JSONSerialization.data(withJSONObject: ["electron-owner-atoms:abc123": owner])
    }

    func testPerThreadAutoReviewHandsBack() {
        XCTAssertTrue(CodexApprovalRouting.handsBack(agent: .codex, sessionID: "t1", globalState: state(thread: "t1", reviewer: "auto_review")))
        XCTAssertTrue(CodexApprovalRouting.handsBack(agent: .codex, sessionID: "t1", globalState: state(thread: "t1", reviewer: "guardian_subagent")))
    }

    func testPerThreadUserOverridesHostGuardianMode() {
        XCTAssertFalse(CodexApprovalRouting.handsBack(agent: .codex, sessionID: "t1", globalState: state(thread: "t1", reviewer: "user", mode: "guardian-approvals")))
    }

    func testNoThreadEntryFallsBackToHostMode() {
        XCTAssertTrue(CodexApprovalRouting.handsBack(agent: .codex, sessionID: "t2", globalState: state(thread: "t1", reviewer: "user", mode: "guardian-approvals")))
        XCTAssertFalse(CodexApprovalRouting.handsBack(agent: .codex, sessionID: "t2", globalState: state(mode: "full-access")))
        XCTAssertFalse(CodexApprovalRouting.handsBack(agent: .codex, sessionID: "t2", globalState: state()))
    }

    func testInvalidOrMissingStateShowsInNotch() {
        XCTAssertFalse(CodexApprovalRouting.handsBack(agent: .codex, sessionID: "t1", globalState: Data("not json".utf8)))
        XCTAssertFalse(CodexApprovalRouting.handsBack(agent: .codex, sessionID: "t1", globalState: nil))
    }

    func testOtherAgentsNeverHandBack() {
        let data = state(thread: "t1", reviewer: "auto_review", mode: "guardian-approvals")
        for agent in AgentKind.allCases where agent != .codex {
            XCTAssertFalse(CodexApprovalRouting.handsBack(agent: agent, sessionID: "t1", globalState: data))
        }
    }
}
