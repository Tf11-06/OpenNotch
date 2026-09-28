import XCTest
@testable import NotchCore

/// Cursor's hook payloads and hooks.json, built from its documented format (not verified against a live Cursor).
final class CursorAgentTests: XCTestCase {
    private func event(_ object: [String: Any]) -> AgentEvent? {
        var payload = object; payload["opennotch_agent"] = "cursor"
        return AgentEvent(json: try! JSONSerialization.data(withJSONObject: payload))
    }

    func testShellExecutionBecomesAnApprovalRequest() throws {
        let e = try XCTUnwrap(event(["hook_event_name": "beforeShellExecution", "conversation_id": "c1", "generation_id": "g1",
                                      "command": "rm -rf build", "cwd": "/Users/me/app", "workspace_roots": ["/Users/me/app"]]))
        XCTAssertEqual(e.name, "PermissionRequest"); XCTAssertEqual(e.agent, .cursor)
        XCTAssertEqual(e.toolName, "Shell"); XCTAssertEqual(e.toolSummary, "rm -rf build")
        XCTAssertEqual(e.sessionID, "c1"); XCTAssertEqual(e.cwd, "/Users/me/app")
        XCTAssertNil(e.allowRule, "no Always rules for Cursor")
        var sessions: [AgentSession] = []
        AgentReducer.apply(e, to: &sessions)
        XCTAssertEqual(sessions.first?.status, .waiting); XCTAssertEqual(sessions.first?.agent, .cursor)
    }
    func testMCPUsesTheToolNameAndArguments() throws {
        let e = try XCTUnwrap(event(["hook_event_name": "beforeMCPExecution", "conversation_id": "c1", "tool_name": "search_docs",
                                      "tool_input": ["query": "swiftui"], "workspace_roots": ["/w"]]))
        XCTAssertEqual(e.name, "PermissionRequest"); XCTAssertEqual(e.toolName, "search_docs"); XCTAssertEqual(e.toolSummary, "swiftui")
        XCTAssertEqual(e.cwd, "/w", "falls back to the first workspace root")
    }
    func testPromptEditAndStopMapToSessionStates() throws {
        var sessions: [AgentSession] = []
        for object in [["hook_event_name": "beforeSubmitPrompt", "conversation_id": "c9", "prompt": "Fix the login bug", "workspace_roots": ["/w/site"]],
                       ["hook_event_name": "afterFileEdit", "conversation_id": "c9", "file_path": "/w/site/login.swift", "edits": []]] as [[String: Any]] {
            AgentReducer.apply(try XCTUnwrap(event(object)), to: &sessions)
        }
        XCTAssertEqual(sessions.first?.status, .working)
        AgentReducer.apply(try XCTUnwrap(event(["hook_event_name": "stop", "conversation_id": "c9", "status": "completed"])), to: &sessions)
        XCTAssertEqual(sessions.first?.status, .idle); XCTAssertEqual(sessions.first?.detail, "Finished")
        XCTAssertEqual(sessions.count, 1, "one chat is one session")
        XCTAssertEqual(sessions.first?.project, "site")
    }
    func testRepliesUseCursorsShape() {
        let allow = AgentHookConfig.permissionReply(agent: .cursor, allow: true)
        XCTAssertEqual(allow["permission"] as? String, "allow"); XCTAssertNil(allow["hookSpecificOutput"])
        XCTAssertEqual(AgentHookConfig.permissionReply(agent: .cursor, allow: false)["permission"] as? String, "deny")
        XCTAssertEqual(AgentHookConfig.handBackReply(agent: .cursor)?["permission"] as? String, "ask")
        XCTAssertNil(AgentHookConfig.handBackReply(agent: .claude), "Claude Code and Codex fall back on empty output")
    }
    func testInstallKeepsOtherHooksAndRemovesOnlyOurs() throws {
        let existing: [String: Any] = ["version": 1, "hooks": ["stop": [["command": "./notify.sh"]], "beforeShellExecution": [["command": "./audit.sh"]]]]
        let installed = AgentHookConfig.install(into: existing, executable: "/Apps/OpenNotch.app/Contents/MacOS/OpenNotch", agent: .cursor)
        let hooks = try XCTUnwrap(installed["hooks"] as? [String: Any])
        XCTAssertEqual((hooks["stop"] as? [[String: Any]])?.count, 2, "their notify script stays")
        XCTAssertEqual((hooks["beforeShellExecution"] as? [[String: Any]])?.first?["command"] as? String, "./audit.sh")
        XCTAssertEqual(AgentHookConfig.installedExecutable(installed), "/Apps/OpenNotch.app/Contents/MacOS/OpenNotch")
        XCTAssertEqual(installed["version"] as? Int, 1)
        // Installing twice does not duplicate.
        let again = AgentHookConfig.install(into: installed, executable: "/Apps/OpenNotch.app/Contents/MacOS/OpenNotch", agent: .cursor)
        XCTAssertEqual(((again["hooks"] as? [String: Any])?["stop"] as? [[String: Any]])?.count, 2)
        // Removing leaves their hooks untouched.
        let removed = AgentHookConfig.remove(from: installed)
        XCTAssertEqual(removed["hooks"] as? NSDictionary, existing["hooks"] as? NSDictionary)
        XCTAssertNil(AgentHookConfig.installedExecutable(removed))
    }
    func testInstallFromNothingCreatesAValidFile() throws {
        let installed = AgentHookConfig.install(into: [:], executable: "/O'Brien/OpenNotch", agent: .cursor)
        XCTAssertEqual(installed["version"] as? Int, 1)
        let hooks = try XCTUnwrap(installed["hooks"] as? [String: Any])
        for event in AgentHookConfig.cursorEvents {
            let command = try XCTUnwrap((hooks[event] as? [[String: Any]])?.first?["command"] as? String)
            XCTAssertTrue(command.hasSuffix("--agent-hook cursor"), command)
        }
        XCTAssertEqual(AgentHookConfig.installedExecutable(installed), "/O'Brien/OpenNotch", "quotes survive the round trip")
        XCTAssertEqual(AgentKind.cursor.badge, "CU"); XCTAssertEqual(AgentKind.cursor.hooksPath, "~/.cursor/hooks.json")
    }
}
