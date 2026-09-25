import Foundation

/// Pure model for AI coding agent sessions reported by Claude Code and Codex hooks.
public enum AgentStatus: String, Equatable { case working, waiting, idle }

/// Coding agents OpenNotch can connect to. Both use the same hook protocol shape.
public enum AgentKind: String, CaseIterable, Identifiable, Equatable {
    case claude, codex
    public var id: String { rawValue }
    public var title: String { self == .claude ? "Claude Code" : "Codex" }
    /// Command used to start a new session in Terminal.
    public var launchCommand: String { self == .claude ? "claude" : "codex" }
    public func resumeCommand(_ session: String) -> String { self == .claude ? "claude --resume \(session)" : "codex resume \(session)" }
    /// The desktop app for "Open new sessions in: App" (the Codex app ships as ChatGPT.app, id com.openai.codex).
    public var appBundleID: String { self == .claude ? "com.anthropic.claudefordesktop" : "com.openai.codex" }
    public var appName: String { self == .claude ? "Claude" : "Codex" }
}

public struct AgentSession: Identifiable, Equatable {
    public var id: String
    public var cwd: String
    public var status: AgentStatus
    public var detail: String
    public var updated: Date
    public var agent: AgentKind
    public var project: String { cwd.isEmpty ? agent.title : (cwd as NSString).lastPathComponent }
    public init(id: String, cwd: String, status: AgentStatus = .idle, detail: String = "", updated: Date = Date(), agent: AgentKind = .claude) {
        self.id = id; self.cwd = cwd; self.status = status; self.detail = detail; self.updated = updated; self.agent = agent
    }
}

public struct AgentEvent: Equatable {
    public var name: String
    public var sessionID: String
    public var cwd: String
    public var toolName: String
    public var toolSummary: String
    public var message: String
    /// Claude Code permission rule for "Always allow" (an exact, literal Bash command). Claude Code only.
    public var allowRule: String?
    /// Which agent sent the event (the hook client tags each line).
    public var agent: AgentKind

    /// Parses one Claude Code hook payload (the JSON the hook receives on stdin).
    public init?(json: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let name = object["hook_event_name"] as? String else { return nil }
        self.name = name
        sessionID = object["session_id"] as? String ?? "unknown"
        cwd = object["cwd"] as? String ?? ""
        var tool = object["tool_name"] as? String ?? ""
        var input = object["tool_input"] as? [String: Any] ?? [:]
        if let data = object["notification_data"] as? [String: Any] {
            tool = data["tool_name"] as? String ?? tool
            input = data["tool_input"] as? [String: Any] ?? input
        }
        toolName = tool
        toolSummary = tool.isEmpty ? "" : AgentEvent.summarize(tool: tool, input: input)
        agent = AgentKind(rawValue: object["opennotch_agent"] as? String ?? "") ?? .claude
        allowRule = agent == .claude ? AgentHookConfig.allowRule(tool: tool, command: input["command"] as? String) : nil
        let text = (object["prompt"] as? String) ?? (object["last_assistant_message"] as? String) ?? (object["message"] as? String) ?? ""
        message = AgentEvent.clip(text, 280)
    }

    /// What an approval is for, shown in full on the permission card: the whole command, the full path
    /// (with ~ for home) so `~/.zshrc` and `./.zshrc` look different, or the tool's arguments.
    public static func summarize(tool: String, input: [String: Any]) -> String {
        // Codex sends shell commands as an argument list; `bash -lc X` is shown as X only when nothing follows it.
        if let parts = input["command"] as? [String], !parts.isEmpty {
            let command = parts.count == 3 && ["bash", "zsh", "sh"].contains((parts[0] as NSString).lastPathComponent) && parts[1].hasPrefix("-") ? parts[2] : parts.joined(separator: " ")
            return clip(command, summaryLimit)
        }
        for key in ["command", "cmd", "file_path", "path", "notebook_path", "url", "pattern", "query", "description", "prompt"] {
            if let value = input[key] as? String, !value.isEmpty {
                return clip(key.hasSuffix("path") ? (value as NSString).abbreviatingWithTildeInPath : value, summaryLimit)
            }
        }
        // Unknown tools (MCP): show their arguments rather than just the name.
        if !input.isEmpty, let data = try? JSONSerialization.data(withJSONObject: input, options: [.sortedKeys]),
           let json = String(data: data, encoding: .utf8) { return clip(json, summaryLimit) }
        return tool
    }
    /// Long enough for real commands; the card scrolls. Anything clipped never gets an "Always" rule.
    public static let summaryLimit = 2000
    static func clip(_ text: String, _ limit: Int) -> String {
        let flat = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return flat.count > limit ? String(flat.prefix(limit - 1)) + "…" : flat
    }
}

public enum AgentReducer {
    /// Idle sessions older than this are removed.
    public static let idleLifetime: TimeInterval = 30 * 60

    public static func apply(_ event: AgentEvent, to sessions: inout [AgentSession], now: Date = Date()) {
        var session = sessions.first(where: { $0.id == event.sessionID }) ?? AgentSession(id: event.sessionID, cwd: event.cwd, updated: now)
        if !event.cwd.isEmpty { session.cwd = event.cwd }
        session.updated = now
        session.agent = event.agent
        switch event.name {
        case "SessionStart": session.status = .idle; session.detail = "Session started"
        case "UserPromptSubmit": session.status = .working; session.detail = event.message.isEmpty ? "Thinking…" : event.message
        case "PreToolUse": session.status = .working; session.detail = "\(event.toolName) · \(event.toolSummary)"
        case "PostToolUse", "PostToolUseFailure": session.status = .working
        case "PermissionRequest": session.status = .waiting; session.detail = "Wants to use \(event.toolName) · \(event.toolSummary)"
        case "Notification": if session.status != .waiting { session.status = .waiting; session.detail = event.message.isEmpty ? "Needs your attention" : event.message }
        case "Stop", "StopFailure": session.status = .idle; session.detail = event.message.isEmpty ? "Finished" : event.message
        case "SessionEnd": sessions.removeAll { $0.id == event.sessionID }; return
        default: break
        }
        if let index = sessions.firstIndex(where: { $0.id == session.id }) { sessions[index] = session } else { sessions.insert(session, at: 0) }
        sessions.sort { $0.updated > $1.updated }
    }

    public static func prune(_ sessions: inout [AgentSession], now: Date = Date()) {
        sessions.removeAll { $0.status == .idle && now.timeIntervalSince($0.updated) > idleLifetime }
    }
}

/// Adds or removes OpenNotch's entries in a Claude Code settings.json object without touching other hooks.
public enum AgentHookConfig {
    public static let marker = "--agent-hook"
    /// Seconds Claude Code / Codex wait on a PermissionRequest hook. The hook client gives up 10 s earlier
    /// and the app drops unanswered requests 20 s earlier, so each layer times out before the one above it.
    public static let permissionTimeout = 300
    static let asyncEvents = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Notification", "Stop"]

    public static func isInstalled(_ settings: [String: Any]) -> Bool { installedExecutable(settings) != nil }
    /// The app path the installed PermissionRequest hook runs, so a moved or rebuilt app can re-point its hooks.
    public static func installedExecutable(_ settings: [String: Any]) -> String? {
        guard let hooks = settings["hooks"] as? [String: Any], let groups = hooks["PermissionRequest"] as? [[String: Any]] else { return nil }
        for group in groups {
            for handler in group["hooks"] as? [[String: Any]] ?? [] {
                if let command = handler["command"] as? String, isOurs(command), let path = executable(in: command) { return path }
            }
        }
        return nil
    }
    /// Reverses the quoting `install` applies: `'<path with '\'' for quotes>' --agent-hook[ codex]`.
    static func executable(in command: String) -> String? {
        guard command.hasPrefix("'"), let end = command.range(of: "' \(marker)", options: .backwards) else { return nil }
        return String(command[command.index(after: command.startIndex)..<end.lowerBound]).replacingOccurrences(of: "'\\''", with: "'")
    }

    public static func install(into settings: [String: Any], executable: String, agent: AgentKind = .claude) -> [String: Any] {
        var result = remove(from: settings)
        var hooks = result["hooks"] as? [String: Any] ?? [:]
        let command = "'\(executable.replacingOccurrences(of: "'", with: "'\\''"))' \(marker)" + (agent == .codex ? " codex" : "")
        // Codex has no Notification event.
        let events = agent == .codex ? asyncEvents.filter { $0 != "Notification" } : asyncEvents
        for event in events + ["PermissionRequest"] {
            var handler: [String: Any] = ["type": "command", "command": command]
            if event == "PermissionRequest" { handler["timeout"] = permissionTimeout } else { handler["async"] = true; handler["timeout"] = 10 }
            var groups = hooks[event] as? [[String: Any]] ?? []
            groups.append(["matcher": "*", "hooks": [handler]])
            hooks[event] = groups
        }
        result["hooks"] = hooks
        return result
    }

    /// Removes only OpenNotch's own handlers. Other handlers in a shared group stay; a group is dropped only
    /// when OpenNotch's handler was its last one.
    public static func remove(from settings: [String: Any]) -> [String: Any] {
        var result = settings
        guard var hooks = result["hooks"] as? [String: Any] else { return result }
        for (event, value) in hooks {
            guard let groups = value as? [[String: Any]] else { continue }
            let kept: [[String: Any]] = groups.compactMap { group in
                guard let handlers = group["hooks"] as? [[String: Any]] else { return group }
                let others = handlers.filter { !isOurs($0["command"] as? String ?? "") }
                if others.count == handlers.count { return group }
                if others.isEmpty { return nil }
                var trimmed = group; trimmed["hooks"] = others; return trimmed
            }
            if kept.isEmpty { hooks.removeValue(forKey: event) } else { hooks[event] = kept }
        }
        if hooks.isEmpty { result.removeValue(forKey: "hooks") } else { result["hooks"] = hooks }
        return result
    }

    /// Hook stdout for a PermissionRequest decision. Codex validates strictly (decision.behavior only);
    /// Claude Code gets the same decision object plus the older permissionDecision fields.
    public static func permissionReply(agent: AgentKind, allow: Bool) -> [String: Any] {
        let behavior = allow ? "allow" : "deny"
        let message = allow ? "Approved from OpenNotch" : "Denied from OpenNotch"
        var output: [String: Any] = ["hookEventName": "PermissionRequest", "decision": ["behavior": behavior, "message": message]]
        if agent == .claude { output["permissionDecision"] = behavior; output["permissionDecisionReason"] = message }
        return ["hookSpecificOutput": output]
    }
    /// "Always" only ever saves one exact, literal Bash command. Other tools get no rule: a bare tool name
    /// would allow every file or URL. Commands Claude Code would read as a pattern (`*`, a `:*` prefix), or
    /// that span lines (any line break, including CR and U+2028), are too long, or contain `)`, get no rule.
    public static func allowRule(tool: String, command: String?) -> String? {
        guard tool == "Bash", let command = command?.trimmingCharacters(in: .whitespaces), !command.isEmpty, command.count <= 300,
              !command.contains(where: { $0.isNewline }), !command.contains("*"), !command.contains(")") else { return nil }
        return "Bash(\(command))"
    }
    /// Adds a rule to permissions.allow, keeping everything else in the settings as it was.
    public static func addAllowRule(_ rule: String, to settings: [String: Any]) -> [String: Any] {
        var result = settings
        var permissions = result["permissions"] as? [String: Any] ?? [:]
        var allow = permissions["allow"] as? [String] ?? []
        if !allow.contains(rule) { allow.append(rule) }
        permissions["allow"] = allow
        result["permissions"] = permissions
        return result
    }
    /// OpenNotch's own handler: the app binary followed by the marker (other tools may use a similar flag).
    static func isOurs(_ command: String) -> Bool {
        (command.hasSuffix(" \(marker)") || command.hasSuffix(" \(marker) codex")) && command.contains("OpenNotch")
    }
}
