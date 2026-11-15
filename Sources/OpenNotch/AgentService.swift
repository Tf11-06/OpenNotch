import AppKit
import Combine
import Darwin
import NotchCore

/// Socket shared by the app (server) and `OpenNotch --agent-hook` (client). Lives in the user's
/// Application Support folder with 0600 permissions, so other users cannot reach it.
enum AgentSocket {
    static var path: String {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OpenNotch/agent.sock").path
    }
    static func address(_ path: String) -> sockaddr_un? {
        var address = sockaddr_un(); address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in buffer.copyBytes(from: bytes) }
        return address
    }
    /// Reads one newline-terminated message in chunks. `deadline` bounds the whole read (not each chunk), so a
    /// peer that dribbles bytes cannot hold a worker thread; SO_RCVTIMEO bounds each wait inside it.
    static func readLine(_ fd: Int32, limit: Int = 2_000_000, deadline: Date = .distantFuture) -> Data? {
        var data = Data(); var buffer = [UInt8](repeating: 0, count: 16_384)
        while data.count < limit, Date() < deadline {
            let count = read(fd, &buffer, buffer.count)
            if count <= 0 { return data.isEmpty ? nil : data }
            if let newline = buffer[0..<count].firstIndex(of: 0x0A) {
                data.append(contentsOf: buffer[0..<newline]); return data
            }
            data.append(contentsOf: buffer[0..<count])
        }
        return nil
    }
    /// True once the other end has closed (the agent was interrupted, or its hook gave up waiting).
    static func peerClosed(_ fd: Int32) -> Bool {
        var entry = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        guard poll(&entry, 1, 0) > 0 else { return false }
        if entry.revents & Int16(POLLHUP | POLLERR | POLLNVAL) != 0 { return true }
        var byte: UInt8 = 0
        return recv(fd, &byte, 1, MSG_PEEK | MSG_DONTWAIT) == 0
    }
    static func noSigPipe(_ fd: Int32) {
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    }
    /// Connects to the socket at `path`; -1 when nothing is listening.
    static func connectClient(_ path: String) -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0, var address = address(path) else { if fd >= 0 { close(fd) }; return -1 }
        noSigPipe(fd)
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        if connected != 0 { close(fd); return -1 }
        return fd
    }
    static func writeAll(_ fd: Int32, _ data: Data) {
        data.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                let written = write(fd, buffer.baseAddress! + offset, buffer.count - offset)
                if written <= 0 { return }
                offset += written
            }
        }
    }
}

/// Files OpenNotch keeps for Claude Code's limits, next to the agent socket (Application Support, 0600).
enum ClaudeUsageFiles {
    static var folder: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("OpenNotch", isDirectory: true) }
    /// The latest `rate_limits` block Claude Code passed to the status line (nothing else from its input is kept).
    static var usage: URL { folder.appendingPathComponent("claude-usage.json") }
    /// The user's own status line, saved while OpenNotch's is installed so it can be run and later restored.
    static var previous: URL { folder.appendingPathComponent("claude-statusline-previous.json") }
}

/// Status line entry point: `OpenNotch --statusline`. Claude Code runs it after each reply and pipes session JSON
/// to stdin. It keeps only the `rate_limits` block for the notch, then runs the user's previous status line
/// (if any) with the same input and prints its output, so their status bar looks the same as before.
enum StatusLineClient {
    static func run() -> Never {
        let raw = FileHandle.standardInput.readDataToEndOfFile()
        if let object = try? JSONSerialization.jsonObject(with: raw) as? [String: Any], let limits = object["rate_limits"] as? [String: Any],
           let data = try? JSONSerialization.data(withJSONObject: ["rate_limits": limits]) {
            try? FileManager.default.createDirectory(at: ClaudeUsageFiles.folder, withIntermediateDirectories: true)
            if (try? data.write(to: ClaudeUsageFiles.usage, options: .atomic)) != nil {
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: ClaudeUsageFiles.usage.path)
            }
        }
        guard let saved = try? Data(contentsOf: ClaudeUsageFiles.previous),
              let entry = try? JSONSerialization.jsonObject(with: saved) as? [String: Any],
              let command = entry["command"] as? String, !command.isEmpty else { exit(0) }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", command]
        let input = Pipe(); task.standardInput = input
        task.standardOutput = FileHandle.standardOutput
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { exit(0) }
        signal(SIGPIPE, SIG_IGN) // a previous status line that exits without reading must not kill this process
        input.fileHandleForWriting.write(raw)
        try? input.fileHandleForWriting.close()
        task.waitUntilExit()
        exit(0)
    }
}

/// Reads Codex's plan usage from Codex itself: starts its local `codex app-server` (the ChatGPT app's bundled one
/// first), asks `account/rateLimits/read`, and stops it again. Nothing is sent anywhere by OpenNotch, the server uses
/// Codex's own sign-in, and only the two usage windows are kept. The protocol is marked experimental by Codex, so
/// every failure just returns nil and the card shows its "no usage" line.
enum CodexAppServer {
    static var candidates: [String] {
        let home = NSHomeDirectory()
        return ["/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex",
                "/Applications/Codex.app/Contents/Resources/codex-cli/bin/codex",
                "\(home)/.npm-global/bin/codex", "/opt/homebrew/bin/codex", "/usr/local/bin/codex", "\(home)/.local/bin/codex"]
            .filter { FileManager.default.isExecutableFile(atPath: $0) }
    }
    /// Collects the server's output line by line and lets a caller wait for the response with a given id.
    private final class Responses: @unchecked Sendable {
        private let lock = NSLock()
        private var buffer = Data()
        private var found: [Int: Data] = [:]
        private var waiting: [Int: DispatchSemaphore] = [:]
        func append(_ data: Data) {
            lock.lock(); defer { lock.unlock() }
            buffer.append(data)
            while let newline = buffer.firstIndex(of: 0x0A) {
                let line = Data(buffer[buffer.startIndex..<newline]); buffer.removeSubrange(buffer.startIndex...newline)
                guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any], let id = object["id"] as? Int else { continue }
                found[id] = line; waiting[id]?.signal()
            }
            if buffer.count > 1_000_000 { buffer.removeAll() }
        }
        func wait(for id: Int, timeout: TimeInterval) -> Data? {
            lock.lock()
            if let line = found[id] { lock.unlock(); return line }
            let semaphore = DispatchSemaphore(value: 0); waiting[id] = semaphore
            lock.unlock()
            _ = semaphore.wait(timeout: .now() + timeout)
            lock.lock(); defer { lock.unlock() }
            return found[id]
        }
    }
    static func fetchUsage(timeout: TimeInterval = 8) -> AgentUsage? {
        signal(SIGPIPE, SIG_IGN)
        for path in candidates { if let usage = query(path, timeout: timeout) { return usage } }
        return nil
    }
    private static func query(_ path: String, timeout: TimeInterval) -> AgentUsage? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = ["app-server"]
        // An npm-installed codex is a node script, and an app started from the Dock has almost no PATH.
        var environment = ProcessInfo.processInfo.environment
        let extra = ["/opt/homebrew/bin", "/usr/local/bin", "\(NSHomeDirectory())/.npm-global/bin", "/usr/bin", "/bin"]
        environment["PATH"] = (extra + [environment["PATH"] ?? ""]).joined(separator: ":")
        task.environment = environment
        let input = Pipe(), output = Pipe()
        task.standardInput = input; task.standardOutput = output; task.standardError = FileHandle.nullDevice
        let responses = Responses()
        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil } else { responses.append(data) }
        }
        do { try task.run() } catch { return nil }
        defer {
            output.fileHandleForReading.readabilityHandler = nil
            try? input.fileHandleForWriting.close()
            if task.isRunning { task.terminate() }
        }
        func send(_ line: String) { try? input.fileHandleForWriting.write(contentsOf: Data((line + "\n").utf8)) }
        send(#"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"OpenNotch","version":"1"}}}"#)
        guard responses.wait(for: 1, timeout: timeout) != nil else { return nil }
        send(#"{"method":"initialized"}"#)
        send(#"{"id":2,"method":"account/rateLimits/read","params":{"excludeResetCreditDetails":true}}"#)
        guard let reply = responses.wait(for: 2, timeout: timeout) else { return nil }
        return UsageLimits.parseCodex(rateLimitsResponse: reply)
    }
}

/// Hook entry point for Claude Code and Codex: `OpenNotch --agent-hook [codex]` reads the hook payload on
/// stdin and forwards it. Never blocks the agent when OpenNotch is not running: it exits 0 with no output.
enum AgentHookClient {
    static func run() -> Never {
        let raw = FileHandle.standardInput.readDataToEndOfFile()
        // `--agent-hook codex` marks Codex; tag the payload so the app knows which agent sent it.
        let agent: AgentKind = CommandLine.arguments.contains("cursor") ? .cursor : (CommandLine.arguments.contains("codex") ? .codex : .claude)
        var input = raw
        if var object = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] {
            object["opennotch_agent"] = agent.rawValue
            // Tool output can be megabytes and the notch never shows it.
            object.removeValue(forKey: "tool_response")
            input = (try? JSONSerialization.data(withJSONObject: object)) ?? raw
        }
        guard let event = AgentEvent(json: input) else { exit(0) }
        signal(SIGPIPE, SIG_IGN)
        let fd = AgentSocket.connectClient(AgentSocket.path)
        guard fd >= 0 else { exit(0) }
        var line = input.filter { $0 != 0x0A && $0 != 0x0D }; line.append(0x0A)
        AgentSocket.writeAll(fd, line)
        guard event.name == "PermissionRequest" else { close(fd); exit(0) }
        var wait = timeval(tv_sec: AgentHookConfig.permissionTimeout - 10, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
        let reply = AgentSocket.readLine(fd); close(fd)
        guard let reply, let object = try? JSONSerialization.jsonObject(with: reply) as? [String: Any], let decision = object["decision"] as? String else { exit(0) }
        // "ask" hands the decision back: Claude Code and Codex do that when a hook prints nothing; Cursor wants it said.
        let answer: [String: Any]? = decision == "allow" || decision == "deny" ? AgentHookConfig.permissionReply(agent: agent, allow: decision == "allow") : AgentHookConfig.handBackReply(agent: agent)
        if let answer, let data = try? JSONSerialization.data(withJSONObject: answer) { FileHandle.standardOutput.write(data) }
        exit(0)
    }
}

struct AgentPermission: Identifiable {
    let id = UUID()
    let sessionID: String
    let project: String
    let tool: String
    let summary: String
    var rule: String? = nil
    var agent: AgentKind = .claude
    let received: Date
    fileprivate let fd: Int32
}

/// The agent is asking the user something (Claude's AskUserQuestion). It is answered in the agent's own
/// app, so OpenNotch only points there; it never holds the request.
struct AgentQuestion: Identifiable {
    let id = UUID()
    let sessionID: String
    let project: String
    let agent: AgentKind
    let received: Date
}

/// A recent Claude Code or Codex session, resumable from Terminal.
struct RecentAgentSession: Identifiable, Equatable {
    var agent: AgentKind = .claude
    let id: String
    let directory: String
    let branch: String?
    let modified: Date
    var project: String { (directory as NSString).lastPathComponent }
}

enum AgentLauncher {
    /// Opens Terminal in `directory` running the agent (optionally resuming a session), via a throwaway .command file.
    static func open(directory: String, agent: AgentKind = .claude, resume: String? = nil) throws {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("OpenNotch/launch", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Clear out old scripts, but not ones Terminal may not have opened yet (two quick launches).
        let keys: Set<URLResourceKey> = [.contentModificationDateKey]
        for old in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        where Date().timeIntervalSince((try? old.resourceValues(forKeys: keys).contentModificationDate) ?? .distantPast) > 60 {
            try? FileManager.default.removeItem(at: old)
        }
        let quote = { (value: String) in "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        var command = agent.launchCommand
        if let resume, resume.allSatisfy({ $0.isHexDigit || $0 == "-" }) { command = agent.resumeCommand(resume) }
        let script = "#!/bin/zsh -l\ncd \(quote(directory)) || exit 1\nclear\nexec \(command)\n"
        let file = folder.appendingPathComponent("\(agent.rawValue)-\(UUID().uuidString.prefix(8)).command")
        try script.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        guard let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { throw RunError.failed("Terminal is not installed.") }
        NSWorkspace.shared.open([file], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
    }
    /// Claude Code and Codex sessions together, newest first.
    static func recentSessions(limit: Int = 6) -> [RecentAgentSession] {
        Array((claudeSessions(limit: limit) + codexSessions(limit: limit)).sorted { $0.modified > $1.modified }.prefix(limit))
    }
    /// Codex keeps rollouts in ~/.codex/sessions/YYYY/MM/DD; the first line (session_meta) has the id and folder.
    /// Only the 40 most recently modified files are opened, and only their first 16 KB.
    static func codexSessions(limit: Int) -> [RecentAgentSession] {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions", isDirectory: true)
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys) else { return [] }
        var files: [(URL, Date)] = []
        for case let file as URL in walker where file.pathExtension == "jsonl" {
            files.append((file, (try? file.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast))
        }
        var seen = Set<String>(), result: [RecentAgentSession] = []
        for (file, modified) in files.sorted(by: { $0.1 > $1.1 }).prefix(40) where result.count < limit {
            guard let handle = try? FileHandle(forReadingFrom: file) else { continue }
            let data = (try? handle.read(upToCount: 16_384)) ?? Data(); try? handle.close()
            guard let first = data.split(separator: UInt8(ascii: "\n")).first,
                  let object = try? JSONSerialization.jsonObject(with: Data(first)) as? [String: Any],
                  let meta = object["payload"] as? [String: Any], let id = meta["id"] as? String, let cwd = meta["cwd"] as? String,
                  FileManager.default.fileExists(atPath: cwd), seen.insert(cwd).inserted else { continue }
            let branch = (meta["git"] as? [String: Any])?["branch"] as? String
            result.append(RecentAgentSession(agent: .codex, id: id, directory: cwd, branch: branch, modified: modified))
        }
        return result
    }
    /// Claude Code's latest limits, as saved by the status line entry (nil until it has run once on a Pro or Max plan).
    static func claudeUsage() -> AgentUsage? {
        guard let data = try? Data(contentsOf: ClaudeUsageFiles.usage) else { return nil }
        let modified = (try? ClaudeUsageFiles.usage.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        return UsageLimits.parseClaude(statusLine: data, recordedAt: modified)
    }
    /// Older Codex versions only: the latest 5-hour and weekly usage from the newest rollouts (by modification time) are read from the end,
    /// 256 KB at most each, until one has a `token_count` event with rate limits. Nothing leaves the Mac.
    static func codexRolloutUsage() -> AgentUsage? {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions", isDirectory: true)
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys) else { return nil }
        var files: [(URL, Date)] = []
        for case let file as URL in walker where file.pathExtension == "jsonl" {
            files.append((file, (try? file.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast))
        }
        for (file, modified) in files.sorted(by: { $0.1 > $1.1 }).prefix(5) {
            guard let handle = try? FileHandle(forReadingFrom: file) else { continue }
            defer { try? handle.close() }
            let size = (try? handle.seekToEnd()) ?? 0
            try? handle.seek(toOffset: size > 262_144 ? size - 262_144 : 0)
            guard let data = try? handle.readToEnd(), let text = String(data: data, encoding: .utf8) else { continue }
            if let usage = UsageLimits.parseCodex(rollout: text, fallback: modified) { return usage }
        }
        return nil
    }
    /// Newest sessions first. Only the newest file of each project folder is opened (one folder is one
    /// project), and only its first 64 KB, so heavy histories cost a handful of reads.
    static func claudeSessions(limit: Int) -> [RecentAgentSession] {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects", isDirectory: true)
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        var files: [(URL, Date)] = []
        for project in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            let newest = ((try? FileManager.default.contentsOfDirectory(at: project, includingPropertiesForKeys: keys)) ?? [])
                .filter { $0.pathExtension == "jsonl" }
                .map { ($0, (try? $0.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast) }
                .max { $0.1 < $1.1 }
            if let newest { files.append(newest) }
        }
        var seen = Set<String>(), result: [RecentAgentSession] = []
        for (file, modified) in files.sorted(by: { $0.1 > $1.1 }).prefix(limit * 3) where result.count < limit {
            guard let handle = try? FileHandle(forReadingFrom: file) else { continue }
            let data = (try? handle.read(upToCount: 65_536)) ?? Data(); try? handle.close()
            var cwd: String?, branch: String?
            for line in data.split(separator: UInt8(ascii: "\n")) {
                guard let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else { continue }
                cwd = cwd ?? object["cwd"] as? String
                if let value = object["gitBranch"] as? String, !value.isEmpty, value != "HEAD" { branch = branch ?? value }
                if cwd != nil && branch != nil { break }
            }
            guard let cwd, FileManager.default.fileExists(atPath: cwd), seen.insert(cwd).inserted else { continue }
            result.append(RecentAgentSession(id: file.deletingPathExtension().lastPathComponent, directory: cwd, branch: branch, modified: modified))
        }
        return result
    }
}

@MainActor final class AgentService: ObservableObject {
    @Published private(set) var recent: [RecentAgentSession] = []
    /// Codex's plan usage (nil until it has reported one). Cursor has no local source.
    @Published private(set) var codexUsage: AgentUsage?
    /// Claude Code's plan usage, available once its status line feeds OpenNotch (see `setClaudeLimits`).
    @Published private(set) var claudeUsage: AgentUsage?
    @Published private(set) var claudeLimitsOn = false
    /// The claude.ai usage page (the Claude app's own view), once the user has connected claude.ai. Opt-in.
    @Published private(set) var claudeWebUsage: AgentUsage?
    @Published private(set) var claudeWebConnected = false
    /// Why the claude.ai usage could not be read, in words for the card (nil when it is fine).
    @Published private(set) var claudeWebStatus: String?
    private var claudeWebLoadedAt: Date?
    private var signIn: ClaudeSignIn?
    /// What the Claude row shows: the claude.ai page when connected, else what terminal Claude Code's status line gave.
    var claudeShownUsage: AgentUsage? { claudeWebUsage ?? claudeUsage }
    private var recentLoadedAt: Date?
    private var codexUsageLoadedAt: Date?
    /// Asks Codex for its usage (at most every 5 minutes unless forced). The newest Codex stores sessions in
    /// compressed files and a database, so its own `app-server` is asked first; the old rollout files are the fallback.
    func loadCodexUsage(force: Bool = false) {
        guard force || Date().timeIntervalSince(codexUsageLoadedAt ?? .distantPast) > 300 else { return }
        codexUsageLoadedAt = Date()
        DispatchQueue.global(qos: .utility).async {
            let usage = CodexAppServer.fetchUsage() ?? AgentLauncher.codexRolloutUsage()
            DispatchQueue.main.async { if self.codexUsage != usage { self.codexUsage = usage } }
        }
    }
    /// Asks claude.ai for the usage page (at most every 5 minutes unless forced) when it is connected.
    func loadClaudeWebUsage(force: Bool = false) {
        guard let key = Keychain.get(ClaudeWebUsage.account) else { claudeWebConnected = false; return }
        claudeWebConnected = true
        guard force || Date().timeIntervalSince(claudeWebLoadedAt ?? .distantPast) > 300 else { return }
        claudeWebLoadedAt = Date()
        Task {
            do {
                let usage = try await ClaudeWebUsage.fetch(sessionKey: key)
                claudeWebUsage = usage; claudeWebStatus = nil
            } catch ClaudeWebError.signedOut {
                // The cookie no longer works: forget it, so the card asks to connect again.
                try? Keychain.set(ClaudeWebUsage.account, value: "")
                claudeWebConnected = false; claudeWebUsage = nil
                claudeWebStatus = loc("claude.ai signed you out. Connect it again.")
            } catch ClaudeWebError.blocked {
                claudeWebStatus = loc("claude.ai is not answering right now. It will try again.")
            } catch {
                claudeWebStatus = loc("Could not read your claude.ai usage. Claude may have changed that page.")
            }
        }
    }
    /// Explains what connecting does, then lets the user sign in on claude.ai or paste their session cookie.
    func connectClaudeWeb() {
        let alert = NSAlert()
        alert.messageText = loc("Connect claude.ai?")
        alert.informativeText = loc("To show your Claude limits like the Claude app does, OpenNotch reads the usage page of your claude.ai account. It keeps only your session cookie, in your Keychain, and sends it only to claude.ai. This is not an official Anthropic feature, so it can stop working at any time. Disconnect whenever you like.")
        alert.addButton(withTitle: loc("Sign in"))
        alert.addButton(withTitle: loc("Paste a cookie…"))
        alert.addButton(withTitle: loc("Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            signIn = ClaudeSignIn { [weak self] key in self?.saveClaudeWebKey(key) }
            signIn?.show()
        case .alertSecondButtonReturn: pasteClaudeCookie()
        default: break
        }
    }
    private func pasteClaudeCookie() {
        let alert = NSAlert()
        alert.messageText = loc("Paste your claude.ai session cookie")
        alert.informativeText = loc("In your browser, copy the value of the sessionKey cookie of claude.ai (it starts with sk-ant-).")
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 24))
        alert.accessoryView = field
        alert.addButton(withTitle: loc("Connect"))
        alert.addButton(withTitle: loc("Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if let key = UsageLimits.claudeSessionKey(fromPasted: field.stringValue) { saveClaudeWebKey(key) }
        else { claudeWebStatus = loc("That does not look like a claude.ai session cookie.") }
    }
    private func saveClaudeWebKey(_ key: String) {
        signIn = nil
        do { try Keychain.set(ClaudeWebUsage.account, value: key) } catch { self.error = error.localizedDescription; return }
        claudeWebStatus = nil
        loadClaudeWebUsage(force: true)
    }
    func disconnectClaudeWeb() {
        try? Keychain.set(ClaudeWebUsage.account, value: "")
        claudeWebConnected = false; claudeWebUsage = nil; claudeWebStatus = nil; claudeWebLoadedAt = nil
    }
    func loadRecent(force: Bool = false) {
        guard force || Date().timeIntervalSince(recentLoadedAt ?? .distantPast) > 60 else { return }
        recentLoadedAt = Date()
        DispatchQueue.global(qos: .utility).async {
            let sessions = AgentLauncher.recentSessions()
            let claude = AgentLauncher.claudeUsage()
            DispatchQueue.main.async {
                if self.claudeUsage != claude { self.claudeUsage = claude }
                if self.recent != sessions { self.recent = sessions }
            }
        }
    }
    /// Starts or resumes a session. New sessions can open the desktop app instead of the CLI; resuming a
    /// specific session always uses the CLI, since only it can reopen a session by id.
    func launch(_ agent: AgentKind = .claude, in directory: String? = nil, resume: String? = nil, inApp: Bool = false) {
        if inApp && resume == nil, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: agent.appBundleID) {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, error in
                guard let error else { return }
                Task { @MainActor in self?.error = error.localizedDescription }
            }
            return
        }
        do { try AgentLauncher.open(directory: directory ?? recent.first?.directory ?? NSHomeDirectory(), agent: agent, resume: resume) }
        catch { self.error = error.localizedDescription }
    }
    static func appInstalled(_ agent: AgentKind) -> Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: agent.appBundleID) != nil }
    @Published private(set) var sessions: [AgentSession] = []
    @Published private(set) var permissions: [AgentPermission] = []
    @Published private(set) var listening = false
    @Published private(set) var hooksInstalled = false
    @Published private(set) var codexHooksInstalled = false
    @Published private(set) var cursorHooksInstalled = false
    /// Cursor is offered only where it is installed (or already connected), so other Macs don't see a chip for an app they don't have.
    @Published private(set) var cursorAvailable = false
    var visibleAgents: [AgentKind] { AgentKind.allCases.filter { $0 != .cursor || cursorAvailable } }
    static let codexHooksURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/hooks.json")
    static let cursorHooksURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".cursor/hooks.json")
    func isConnected(_ agent: AgentKind) -> Bool {
        switch agent { case .claude: return hooksInstalled; case .codex: return codexHooksInstalled; case .cursor: return cursorHooksInstalled }
    }
    var anyConnected: Bool { hooksInstalled || codexHooksInstalled || cursorHooksInstalled }
    @Published var error: String?
    /// Called when a permission request arrives so the notch can reveal it. Returns false when no approval
    /// card can be shown (Agentic Coding off, notch hidden); the request then goes straight back to the agent.
    var onPermission: (() -> Bool)?
    private var listener: Int32 = -1
    /// Inode of the socket this instance bound, so quitting never removes another instance's socket.
    private var socketInode: ino_t = 0
    private var expiryTimer: Timer?
    /// Pending approvals beyond this are handed back to the agent at once (each holds a descriptor).
    static let maxPending = 16
    /// Concurrent connections still sending their message.
    nonisolated private static let readers = DispatchSemaphore(value: 32)
    static let settingsURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")

    @Published var questions: [AgentQuestion] = []
    var needsAttention: Bool { !permissions.isEmpty }
    /// Opens the agent's app so the question can be answered there, and clears the pointer to it.
    func openQuestion(_ question: AgentQuestion) {
        questions.removeAll { $0.id == question.id }
        onQuestionDone?(true)
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: question.agent.appBundleID) {
            // Claude's desktop app resumes a Code session by id; Codex and Cursor just come forward.
            if question.agent == .claude, let link = URL(string: "claude://code/continue?session=\(question.sessionID)") {
                let config = NSWorkspace.OpenConfiguration()
                NSWorkspace.shared.open([link], withApplicationAt: app, configuration: config)
            } else { NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) }
        } else { launch(question.agent) }
    }
    /// The notch should close after a question (`true` once it was opened, `false` after the pointer-free timeout).
    var onQuestionDone: ((Bool) -> Void)?
    var activeCount: Int { sessions.filter { $0.status != .idle }.count }

    func start() {
        guard listener < 0 else { return }
        let path = AgentSocket.path
        try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        // Another running copy (e.g. a dist build next to /Applications) keeps the socket (and its hooks); don't strand it.
        let probe = AgentSocket.connectClient(path)
        if probe >= 0 { close(probe); refreshHookStatus(repoint: false); error = "Another OpenNotch is already receiving agent events. Quit it to use this copy."; return }
        refreshHookStatus()
        unlink(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0, var address = AgentSocket.address(path) else { error = "Could not create the agent socket."; return }
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0, chmod(path, 0o600) == 0, listen(fd, 16) == 0 else {
            close(fd); error = "Could not listen for coding agents (\(String(cString: strerror(errno))))."; return
        }
        var info = stat(); if stat(path, &info) == 0 { socketInode = info.st_ino }
        listener = fd; listening = true
        Thread.detachNewThread { [weak self] in
            while true {
                let client = accept(fd, nil, nil)
                if client < 0 { if errno == EINTR { continue }; return }
                AgentSocket.noSigPipe(client)
                guard AgentService.readers.wait(timeout: .now()) == .success else { close(client); continue }
                DispatchQueue.global(qos: .userInitiated).async {
                    defer { AgentService.readers.signal() }
                    var wait = timeval(tv_sec: 2, tv_usec: 0)
                    setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
                    guard let line = AgentSocket.readLine(client, deadline: Date().addingTimeInterval(5)) else { close(client); return }
                    Task { @MainActor in
                        if let self { self.receive(line, fd: client) } else { close(client) }
                    }
                }
            }
        }
        // Checks for cancelled requests often enough that a dead card disappears within seconds.
        let expiry = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.expireStale() }
        }
        expiry.tolerance = 2
        expiryTimer = expiry
    }

    func stop() {
        expiryTimer?.invalidate(); expiryTimer = nil
        permissions.forEach { close($0.fd) }; permissions = []
        if listener >= 0 {
            close(listener); listener = -1
            var info = stat()
            if stat(AgentSocket.path, &info) == 0, info.st_ino == socketInode { unlink(AgentSocket.path) }
        }
        listening = false
    }

    private func receive(_ line: Data, fd: Int32) {
        guard let event = AgentEvent(json: line) else { close(fd); return }
        AgentReducer.apply(event, to: &sessions)
        // Any later activity means the question was answered.
        if event.name != "PermissionRequest" || event.toolName != "AskUserQuestion" {
            questions.removeAll { $0.sessionID == event.sessionID }
        }
        guard event.name == "PermissionRequest" else { close(fd); return }
        let project = sessions.first(where: { $0.id == event.sessionID })?.project ?? event.agent.title
        if event.toolName == "AskUserQuestion" {
            // A question, not an approval: hand it straight back so the agent asks in its own app.
            DispatchQueue.global(qos: .userInitiated).async {
                AgentSocket.writeAll(fd, Data("{\"decision\":\"ask\"}\n".utf8)); close(fd)
            }
            questions.removeAll { $0.sessionID == event.sessionID }
            questions.append(AgentQuestion(sessionID: event.sessionID, project: project, agent: event.agent, received: Date()))
            _ = onPermission?()
            // Nobody touched it: close the notch again rather than leaving it open.
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in if self?.questions.isEmpty == false { self?.onQuestionDone?(false) } }
            return
        }
        let permission = AgentPermission(sessionID: event.sessionID, project: project, tool: event.toolName, summary: event.toolSummary, rule: event.allowRule, agent: event.agent, received: Date(), fd: fd)
        permissions.append(permission)
        // Nowhere to answer it (or too many waiting): hand it back to the agent's own prompt right away.
        if permissions.count > Self.maxPending || onPermission?() == false { answer(permission, allow: nil) }
    }

    /// Answers a pending request. `nil` hands the decision back to Claude Code's own prompt.
    func answer(_ permission: AgentPermission, allow: Bool?) {
        // Only once: a double click must not write to (or close) a descriptor that's already been reused.
        guard permissions.contains(where: { $0.id == permission.id }) else { return }
        permissions.removeAll { $0.id == permission.id }
        let decision = allow.map { $0 ? "allow" : "deny" } ?? "ask"
        let fd = permission.fd
        DispatchQueue.global(qos: .userInitiated).async {
            AgentSocket.writeAll(fd, Data("{\"decision\":\"\(decision)\"}\n".utf8)); close(fd)
        }
        if let index = sessions.firstIndex(where: { $0.id == permission.sessionID }) {
            sessions[index].status = allow == false ? .idle : .working
            sessions[index].detail = allow == nil ? "Waiting in terminal" : (allow! ? "Approved \(permission.tool)" : "Denied \(permission.tool)")
        }
    }

    /// Drops requests whose agent went away and hands back ones about to time out; prunes idle sessions.
    /// Publishes only when something changed, so the idle timer never re-renders the notch.
    private func expireStale() {
        let now = Date()
        for permission in permissions where AgentSocket.peerClosed(permission.fd) { cancel(permission) }
        for permission in permissions where now.timeIntervalSince(permission.received) > Double(AgentHookConfig.permissionTimeout - 20) {
            answer(permission, allow: nil)
        }
        let freshQuestions = questions.filter { now.timeIntervalSince($0.received) < 600 }
        if freshQuestions.count != questions.count { questions = freshQuestions }
        var pruned = sessions; AgentReducer.prune(&pruned, now: now)
        if pruned != sessions { sessions = pruned }
    }
    /// The agent stopped waiting (interrupted or timed out): remove the card without answering.
    private func cancel(_ permission: AgentPermission) {
        guard permissions.contains(where: { $0.id == permission.id }) else { return }
        permissions.removeAll { $0.id == permission.id }
        close(permission.fd)
        if let index = sessions.firstIndex(where: { $0.id == permission.sessionID }), sessions[index].status == .waiting {
            sessions[index].status = .idle; sessions[index].detail = "Request cancelled"
        }
    }
    /// False (and the card is removed) when the agent already stopped waiting for this request.
    func stillWaiting(_ permission: AgentPermission) -> Bool {
        guard permissions.contains(where: { $0.id == permission.id }) else { return false }
        guard permission.fd >= 0, AgentSocket.peerClosed(permission.fd) else { return true }
        cancel(permission); error = "That request was already cancelled in \(permission.agent.title)."
        return false
    }

    // MARK: Claude Code settings

    /// Reads which agents have OpenNotch hooks. If the app has moved since they were written (a rebuild, or
    /// dist → /Applications) and the old binary is gone, the hooks are re-pointed at this copy.
    func refreshHookStatus(repoint: Bool = true) {
        claudeWebConnected = Keychain.get(ClaudeWebUsage.account) != nil
        for agent in AgentKind.allCases {
            let url = Self.configURL(agent)
            let settings = (try? Data(contentsOf: url)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            let installed = AgentHookConfig.installedExecutable(settings)
            if repoint, let installed, let current = Bundle.main.executablePath, installed != current,
               !FileManager.default.fileExists(atPath: installed), !current.contains("/AppTranslocation/") {
                try? updateJSON(at: url) { AgentHookConfig.install(into: $0, executable: current, agent: agent) }
                // Codex re-checks changed hooks: they won't run until trusted again with /hooks.
                if agent == .codex { error = "OpenNotch moved, so its Codex hooks were updated. Run /hooks in Codex once to trust them again." }
            }
            if agent == .claude {
                claudeLimitsOn = StatusLineConfig.isOurs(settings["statusLine"])
                // A moved app would leave an empty status line: point it at this copy, like the hooks.
                if repoint, claudeLimitsOn, let command = (settings["statusLine"] as? [String: Any])?["command"] as? String,
                   let path = AgentHookConfig.executable(in: command.replacingOccurrences(of: StatusLineConfig.marker, with: AgentHookConfig.marker)),
                   let current = Bundle.main.executablePath, path != current, !FileManager.default.fileExists(atPath: path), !current.contains("/AppTranslocation/") {
                    try? updateJSON(at: url) { StatusLineConfig.install(into: $0, executable: current) }
                }
            }
            switch agent {
            case .claude: hooksInstalled = installed != nil
            case .codex: codexHooksInstalled = installed != nil
            case .cursor: cursorHooksInstalled = installed != nil
            }
        }
        cursorAvailable = cursorHooksInstalled || Self.appInstalled(.cursor)
    }
    static func configURL(_ agent: AgentKind) -> URL {
        switch agent { case .claude: return settingsURL; case .codex: return codexHooksURL; case .cursor: return cursorHooksURL }
    }

    /// Allow this call and save its exact rule to ~/.claude/settings.json so Claude Code stops asking.
    func alwaysAllow(_ permission: AgentPermission) {
        guard stillWaiting(permission) else { return }
        guard let rule = permission.rule else { answer(permission, allow: true); return }
        do {
            try updateJSON(at: Self.settingsURL) { AgentHookConfig.addAllowRule(rule, to: $0) }
            answer(permission, allow: true)
        } catch { self.error = error.localizedDescription }
    }
    /// Read-modify-write of a JSON settings file. Follows a symlinked file (dotfiles) to its target, keeps
    /// the file's permissions, and saves a private backup of the original the first time only. Claude Code
    /// or Codex may edit the same file (no shared lock exists), so the file is re-read just before the
    /// atomic write and the whole update starts over if it changed in between.
    private func updateJSON(at link: URL, _ transform: ([String: Any]) -> [String: Any]) throws {
        let url = link.resolvingSymlinksInPath()
        let current = { FileManager.default.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil }
        for _ in 0..<3 {
            let original = try current()
            var settings: [String: Any] = [:]
            var mode: Any?
            if let original {
                guard let parsed = try JSONSerialization.jsonObject(with: original) as? [String: Any] else {
                    throw RunError.failed("\((link.path as NSString).abbreviatingWithTildeInPath) is not a JSON object; it was left unchanged.")
                }
                settings = parsed
                mode = try? FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions]
            }
            let data = try JSONSerialization.data(withJSONObject: transform(settings), options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            guard try current() == original else { continue }
            if let original {
                let backup = url.appendingPathExtension("opennotch-backup")
                if !FileManager.default.fileExists(atPath: backup.path) {
                    _ = FileManager.default.createFile(atPath: backup.path, contents: original, attributes: [.posixPermissions: 0o600])
                }
            } else {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            }
            try data.write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: mode ?? 0o600], ofItemAtPath: url.path)
            return
        }
        throw RunError.failed("\((link.path as NSString).abbreviatingWithTildeInPath) kept changing while OpenNotch saved it; try again.")
    }
    /// Called after an agent is connected, so the approval card has a module to appear in.
    var onConnect: (() -> Void)?
    /// Adds or removes OpenNotch hooks in ~/.claude/settings.json or ~/.codex/hooks.json (same shape).
    /// Codex asks you to review new hooks once (/hooks in Codex) before they run.
    func setConnected(_ agent: AgentKind, _ on: Bool) {
        do {
            guard let executable = Bundle.main.executablePath else { throw RunError.failed("Could not locate the OpenNotch executable.") }
            try updateJSON(at: Self.configURL(agent)) { on ? AgentHookConfig.install(into: $0, executable: executable, agent: agent) : AgentHookConfig.remove(from: $0) }
            error = nil
            if on { onConnect?() }
        } catch { self.error = error.localizedDescription }
        refreshHookStatus()
    }

    /// Turns Claude Code's limits on or off. Claude Code only gives its 5-hour and weekly usage to a status line
    /// command, so this sets OpenNotch as that command (a status line you already have is saved, still run and
    /// shown as before, and restored when this is turned off). A backup of settings.json is kept as for hooks.
    func setClaudeLimits(_ on: Bool) {
        do {
            guard let executable = Bundle.main.executablePath else { throw RunError.failed("Could not locate the OpenNotch executable.") }
            var previous: [String: Any]?
            if on {
                try FileManager.default.createDirectory(at: ClaudeUsageFiles.folder, withIntermediateDirectories: true)
                try updateJSON(at: Self.settingsURL) { settings in
                    previous = StatusLineConfig.previous(in: settings)
                    return StatusLineConfig.install(into: settings, executable: executable)
                }
                // Only a status line that was really replaced is saved; re-enabling must not overwrite it with nothing.
                if let previous, let data = try? JSONSerialization.data(withJSONObject: previous) {
                    try data.write(to: ClaudeUsageFiles.previous, options: .atomic)
                    try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: ClaudeUsageFiles.previous.path)
                }
            } else {
                let saved = (try? Data(contentsOf: ClaudeUsageFiles.previous)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                try updateJSON(at: Self.settingsURL) { StatusLineConfig.remove(from: $0, restoring: saved) }
                try? FileManager.default.removeItem(at: ClaudeUsageFiles.previous)
                try? FileManager.default.removeItem(at: ClaudeUsageFiles.usage)
                claudeUsage = nil
            }
            error = nil
        } catch { self.error = error.localizedDescription }
        refreshHookStatus()
    }

    /// Fixture data for the capture gallery.
    func loadPreview(permission: Bool = true) {
        recent = [RecentAgentSession(id: "r1", directory: "/Users/you/website", branch: "feature/nav", modified: Date().addingTimeInterval(-3600)),
                  RecentAgentSession(id: "r2", directory: "/Users/you/notes", branch: nil, modified: Date().addingTimeInterval(-86_400))]
        recentLoadedAt = Date()
        sessions = [AgentSession(id: "a", cwd: "/Users/you/OpenNotch", status: .waiting, detail: "Wants to use Bash · swift test"),
                    AgentSession(id: "b", cwd: "/Users/you/website", status: .working, detail: "Edit · index.html"),
                    AgentSession(id: "c", cwd: "/Users/you/notes", status: .idle, detail: "Finished · Summary written to README.md")]
        permissions = permission ? [AgentPermission(sessionID: "a", project: "OpenNotch", tool: "Bash", summary: "swift test --parallel", rule: "Bash(swift test --parallel)", received: Date(), fd: -1)] : []
        if !permission { sessions.removeFirst() }
    }
}
