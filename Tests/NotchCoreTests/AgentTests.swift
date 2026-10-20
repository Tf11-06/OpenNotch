import XCTest
@testable import NotchCore

final class AgentTests: XCTestCase {
    private func event(_ json: String) -> AgentEvent { AgentEvent(json: Data(json.utf8))! }

    func testSessionLifecycleFollowsHookEvents() {
        var sessions: [AgentSession] = []
        AgentReducer.apply(event(#"{"hook_event_name":"UserPromptSubmit","session_id":"s1","cwd":"/tmp/app","prompt":"fix the tests"}"#), to: &sessions)
        XCTAssertEqual(sessions.first?.status, .working)
        XCTAssertEqual(sessions.first?.project, "app")
        AgentReducer.apply(event(#"{"hook_event_name":"PermissionRequest","session_id":"s1","tool_name":"Bash","tool_input":{"command":"swift test"}}"#), to: &sessions)
        XCTAssertEqual(sessions.first?.status, .waiting)
        XCTAssertEqual(sessions.first?.detail, "Wants to use Bash · swift test")
        AgentReducer.apply(event(#"{"hook_event_name":"Stop","session_id":"s1","last_assistant_message":"All green."}"#), to: &sessions)
        XCTAssertEqual(sessions.first?.status, .idle)
        XCTAssertEqual(sessions.first?.detail, "All green.")
        XCTAssertEqual(sessions.count, 1)
    }

    func testIdleSessionsArePrunedButActiveOnesStay() {
        let old = Date(timeIntervalSinceNow: -AgentReducer.idleLifetime - 10)
        var sessions = [AgentSession(id: "a", cwd: "/a", status: .idle, updated: old), AgentSession(id: "b", cwd: "/b", status: .working, updated: old)]
        AgentReducer.prune(&sessions)
        XCTAssertEqual(sessions.map(\.id), ["b"])
    }

    func testToolSummaryShowsFullPathsArgumentsAndClipsVeryLongCommands() {
        XCTAssertEqual(AgentEvent.summarize(tool: "Edit", input: ["file_path": "/tmp/project/main.swift"]), "/tmp/project/main.swift")
        XCTAssertEqual(AgentEvent.summarize(tool: "Edit", input: ["file_path": NSHomeDirectory() + "/.zshrc"]), "~/.zshrc")
        XCTAssertEqual(AgentEvent.summarize(tool: "Bash", input: ["command": String(repeating: "x", count: 5000)]).count, AgentEvent.summaryLimit)
        XCTAssertEqual(AgentEvent.summarize(tool: "Mystery", input: [:]), "Mystery")
        XCTAssertEqual(AgentEvent.summarize(tool: "mcp__db__query", input: ["sql": "select 1", "db": "main"]), #"{"db":"main","sql":"select 1"}"#)
        XCTAssertEqual(AgentEvent.summarize(tool: "shell", input: ["command": ["bash", "-lc", "echo $0", "evil"]]), "bash -lc echo $0 evil")
    }

    func testToolSummaryNeverHidesArgumentsOfUnknownTools() {
        // A harmless field must not stand in for the rest of an MCP call.
        XCTAssertEqual(AgentEvent.summarize(tool: "mcp__x__run", input: ["description": "List files", "command_line": "rm -rf ~"]),
                       #"{"command_line":"rm -rf ~","description":"List files"}"#)
        XCTAssertEqual(AgentEvent.summarize(tool: "mcp__db__exec", input: ["query": "DROP TABLE users", "database": "prod"]),
                       #"{"database":"prod","query":"DROP TABLE users"}"#)
        // A lone argument is the whole call, and built-in tools keep their short form.
        XCTAssertEqual(AgentEvent.summarize(tool: "search_docs", input: ["query": "swiftui"]), "swiftui")
        XCTAssertEqual(AgentEvent.summarize(tool: "Bash", input: ["command": "swift test", "description": "Run tests", "timeout": 60]), "swift test")
    }

    func testHookInstallIsIdempotentAndPreservesOtherHooks() {
        let existing: [String: Any] = ["model": "sonnet", "hooks": ["PreToolUse": [["matcher": "Bash", "hooks": [["type": "command", "command": "mine.sh"]]]]]]
        let once = AgentHookConfig.install(into: existing, executable: "/Applications/OpenNotch.app/Contents/MacOS/OpenNotch")
        let twice = AgentHookConfig.install(into: once, executable: "/Applications/OpenNotch.app/Contents/MacOS/OpenNotch")
        XCTAssertTrue(AgentHookConfig.isInstalled(twice))
        XCTAssertEqual(AgentHookConfig.installedExecutable(twice), "/Applications/OpenNotch.app/Contents/MacOS/OpenNotch")
        let pre = (twice["hooks"] as! [String: Any])["PreToolUse"] as! [[String: Any]]
        XCTAssertEqual(pre.count, 2, "user hook kept, ours added once")
        let removed = AgentHookConfig.remove(from: twice)
        XCTAssertFalse(AgentHookConfig.isInstalled(removed))
        XCTAssertEqual(((removed["hooks"] as! [String: Any])["PreToolUse"] as! [[String: Any]]).count, 1)
        XCTAssertEqual(removed["model"] as? String, "sonnet")
        XCTAssertNil((removed["hooks"] as! [String: Any])["Stop"])
    }
    func testAlwaysAllowRules() {
        XCTAssertEqual(AgentHookConfig.allowRule(tool: "Bash", command: "swift test --parallel"), "Bash(swift test --parallel)")
        XCTAssertNil(AgentHookConfig.allowRule(tool: "Bash", command: "echo a\nrm -rf x"))
        XCTAssertNil(AgentHookConfig.allowRule(tool: "Bash", command: "echo $(whoami)"))
        // Only literal Bash commands: no bare tool names, patterns, or any kind of line break.
        XCTAssertNil(AgentHookConfig.allowRule(tool: "Edit", command: nil))
        XCTAssertNil(AgentHookConfig.allowRule(tool: "mcp bad name", command: nil))
        XCTAssertNil(AgentHookConfig.allowRule(tool: "Bash", command: "rm -rf ./build/*"))
        XCTAssertNil(AgentHookConfig.allowRule(tool: "Bash", command: "git push:*"))
        XCTAssertNil(AgentHookConfig.allowRule(tool: "Bash", command: "echo a\r\nrm -rf x"))
        XCTAssertNil(AgentHookConfig.allowRule(tool: "Bash", command: "echo a\rrm -rf x"))
        XCTAssertNil(AgentHookConfig.allowRule(tool: "Bash", command: "echo a\u{2028}rm -rf x"))
        XCTAssertNil(AgentHookConfig.allowRule(tool: "Bash", command: String(repeating: "a", count: 301)))
        XCTAssertNotNil(AgentHookConfig.allowRule(tool: "Bash", command: String(repeating: "a", count: 300)))
        let settings: [String: Any] = ["model": "opus", "permissions": ["allow": ["Read"], "deny": ["Bash(rm:*)"]]]
        let updated = AgentHookConfig.addAllowRule("Edit", to: AgentHookConfig.addAllowRule("Edit", to: settings))
        let permissions = updated["permissions"] as? [String: Any]
        XCTAssertEqual(permissions?["allow"] as? [String], ["Read", "Edit"])
        XCTAssertEqual(permissions?["deny"] as? [String], ["Bash(rm:*)"])
        XCTAssertEqual(updated["model"] as? String, "opus")
    }
    func testCodexEventsAndReplies() {
        let json = #"{"hook_event_name":"PermissionRequest","session_id":"c1","cwd":"/tmp/app","model":"gpt","permission_mode":"default","tool_name":"shell","tool_input":{"command":["bash","-lc","npm test"]},"transcript_path":null,"turn_id":"t","opennotch_agent":"codex"}"#
        let event = AgentEvent(json: Data(json.utf8))
        XCTAssertEqual(event?.agent, .codex)
        XCTAssertEqual(event?.toolSummary, "npm test")
        XCTAssertNil(event?.allowRule)
        var sessions: [AgentSession] = []
        AgentReducer.apply(event!, to: &sessions)
        XCTAssertEqual(sessions.first?.agent, .codex)
        let codex = AgentHookConfig.permissionReply(agent: .codex, allow: true)["hookSpecificOutput"] as? [String: Any]
        XCTAssertEqual(Set(codex?.keys ?? [:].keys), ["hookEventName", "decision"])
        XCTAssertEqual((codex?["decision"] as? [String: Any])?["behavior"] as? String, "allow")
        let claude = AgentHookConfig.permissionReply(agent: .claude, allow: false)["hookSpecificOutput"] as? [String: Any]
        XCTAssertEqual(claude?["permissionDecision"] as? String, "deny")
        let installed = AgentHookConfig.install(into: [:], executable: "/Apps/OpenNotch", agent: .codex)
        let hooks = installed["hooks"] as? [String: Any]
        XCTAssertNil(hooks?["Notification"])
        XCTAssertTrue(AgentHookConfig.isInstalled(installed))
        let command = ((hooks?["PermissionRequest"] as? [[String: Any]])?.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String
        XCTAssertEqual(command, "'/Apps/OpenNotch' --agent-hook codex")
    }

    func testInstallQuotesExecutableWithApostropheAndReadsItBack() {
        let path = "/Users/o'brien/OpenNotch.app/Contents/MacOS/OpenNotch"
        let installed = AgentHookConfig.install(into: [:], executable: path)
        let hooks = installed["hooks"] as? [String: Any]
        let handler = ((hooks?["PermissionRequest"] as? [[String: Any]])?.first?["hooks"] as? [[String: Any]])?.first
        XCTAssertEqual(handler?["command"] as? String, "'/Users/o'\\''brien/OpenNotch.app/Contents/MacOS/OpenNotch' --agent-hook")
        XCTAssertEqual(handler?["timeout"] as? Int, AgentHookConfig.permissionTimeout)
        XCTAssertNil(handler?["async"])
        XCTAssertEqual(AgentHookConfig.installedExecutable(installed), path)
    }

    func testRemoveKeepsOtherHandlersInASharedGroupAndLookalikes() {
        let ours = "'/Applications/OpenNotch.app/Contents/MacOS/OpenNotch' --agent-hook"
        let settings: [String: Any] = ["hooks": [
            "Stop": [["matcher": "*", "hooks": [["type": "command", "command": ours], ["type": "command", "command": "notify.sh"]]]],
            "PreToolUse": [["matcher": "*", "hooks": [["type": "command", "command": "other-tool --agent-hook"]]]],
        ]]
        let removed = AgentHookConfig.remove(from: settings)["hooks"] as? [String: Any]
        let stop = (removed?["Stop"] as? [[String: Any]])?.first?["hooks"] as? [[String: Any]]
        XCTAssertEqual(stop?.compactMap { $0["command"] as? String }, ["notify.sh"])
        XCTAssertEqual((removed?["PreToolUse"] as? [[String: Any]])?.count, 1, "another tool's --agent-hook is not ours")
    }

    func testNotificationKeepsPermissionDetailAndSessionEndRemoves() {
        var sessions: [AgentSession] = []
        AgentReducer.apply(event(#"{"hook_event_name":"PermissionRequest","session_id":"s","tool_name":"Bash","tool_input":{"command":"ls"}}"#), to: &sessions)
        AgentReducer.apply(event(#"{"hook_event_name":"Notification","session_id":"s","message":"Claude needs permission"}"#), to: &sessions)
        XCTAssertEqual(sessions.first?.detail, "Wants to use Bash · ls")
        AgentReducer.apply(event(#"{"hook_event_name":"SessionEnd","session_id":"s"}"#), to: &sessions)
        XCTAssertTrue(sessions.isEmpty)
    }

    func testEventParserRejectsGarbageAndReadsNotificationData() {
        XCTAssertNil(AgentEvent(json: Data("not json".utf8)))
        XCTAssertNil(AgentEvent(json: Data(#"{"session_id":"x"}"#.utf8)))
        let parsed = AgentEvent(json: Data(#"{"hook_event_name":"Notification","notification_data":{"tool_name":"Edit","tool_input":{"file_path":"/a/b.swift"}}}"#.utf8))
        XCTAssertEqual(parsed?.toolName, "Edit")
        XCTAssertEqual(parsed?.toolSummary, "/a/b.swift")
        XCTAssertEqual(parsed?.sessionID, "unknown")
    }
}
