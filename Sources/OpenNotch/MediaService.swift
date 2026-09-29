import AppKit
import Combine
import NotchCore

enum RunError: LocalizedError {
    case failed(String)
    var errorDescription: String? { if case .failed(let text) = self { return text }; return nil }
}
enum Command {
    static func run(_ executable: String, _ arguments: [String], timeout: Double = 20) async throws -> String {
        try await Task.detached(priority: .utility) {
            let process = Process(); let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: executable); process.arguments = arguments
            process.standardOutput = pipe; process.standardError = pipe
            try process.run()
            let timeoutJob = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timeoutJob)
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit(); timeoutJob.cancel()
            let output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            guard process.terminationStatus == 0 else { throw RunError.failed(output.isEmpty ? "The operation did not complete." : String(output.prefix(500))) }
            return output
        }.value
    }
}
/// Reads system-wide Now Playing through the vendored MediaRemote adapter (any app, including browsers).
/// Falls back to Music/Spotify AppleScript when a specific player is chosen.
@MainActor final class MediaService: ObservableObject {
    @Published var title = "Nothing playing"
    @Published var artist = "Start playing something on your Mac"
    @Published var album = ""
    /// True while a real track is loaded (placeholder text otherwise).
    @Published var hasTrack = false
    @Published var playing = false {
        didSet { if playing { pausedSince = nil; pausedDismissed = false } else if pausedSince == nil { pausedSince = Date() } }
    }
    /// Apps to keep out of the notch and the pause rule, set from Settings.
    var filter = MediaFilter() { didSet { if filter.hides(bundleID: sourceBundleID) { clearTrack() } } }
    /// Told when a new app is first seen playing, so Settings can list it.
    var onSourcePlaying: ((String) -> Void)?
    private var pausedSince: Date?
    /// A long-paused track was dismissed; it stays gone until playback resumes.
    private var pausedDismissed = false
    @Published var shuffleOn = false
    /// 1 off, 2 one track, 3 all (MediaRemote repeat modes).
    @Published var repeatMode = 1
    @Published var duration: Double = 0
    @Published var position: Double = 0
    @Published var artwork: NSImage?
    @Published var error: String?
    @Published var sourceBundleID: String? { didSet { if sourceBundleID != oldValue { refreshSource() } } }
    @Published private(set) var controlling = false
    /// The playing app's icon and name, looked up once per source change (not on every render).
    @Published private(set) var sourceIcon: NSImage?
    @Published private(set) var sourceName = "Now Playing"
    private var busy = false
    /// Identifies the artwork currently shown: a Spotify URL, or a short fingerprint of MediaRemote's image data.
    private var artworkURL: String?
    private var sampledAt = Date()
    private var currentApp = "" { didSet { if currentApp != oldValue { refreshSource() } } }
    /// Write end of the helper's stdin; the watchdog ends the helper when this closes (OpenNotch quit or crashed).
    private var streamLifeline: Pipe?
    private static let timestampFormatter = ISO8601DateFormatter()
    private var streamStartedAt = Date.distantPast
    private var generation = UUID()
    private var stream: Process?
    private var streamBuffer = Data()
    private var nowPlaying: [String: Any] = [:]
    private var streamRestarts = 0

    static let systemSource = "Auto"

    /// Whether the system Now Playing helper can run here. It needs Apple's own /usr/bin/perl (macOS only lets
    /// Apple-signed programs read Now Playing); if that is ever removed or blocked, "Any app" falls back to
    /// Music and Spotify through AppleScript instead of going silent.
    enum Helper: Equatable { case unknown, working, unavailable(String) }
    @Published private(set) var helper = Helper.unknown
    /// The player used while the helper is unavailable and "Any app" is chosen.
    private var fallbackApp: String {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty
            && !NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty ? "Spotify" : "Music"
    }
    func probeHelper() async {
        guard let paths = adapterPaths else { helper = .unavailable("The helper isn't in this build."); return }
        guard FileManager.default.isExecutableFile(atPath: "/usr/bin/perl") else { helper = .unavailable("macOS no longer includes Perl."); return }
        do { _ = try await Command.run("/usr/bin/perl", [paths.script, paths.framework, "test"], timeout: 8); helper = .working }
        catch { helper = .unavailable(error.localizedDescription) }
    }
    /// Runs the helper as a child and ends it on SIGTERM, or when OpenNotch goes away: the watchdog blocks
    /// reading a pipe from OpenNotch (fd 3), which reaches end-of-file the moment OpenNotch exits or crashes.
    /// Event-driven, so nothing wakes up while it waits (a polling loop would spawn `sleep` all day).
    static let watchdog = """
    exec 3<&0
    "$0" "$@" </dev/null 3<&- & child=$!
    (cat <&3 >/dev/null; kill $child 2>/dev/null) & watch=$!
    exec 3<&-
    trap 'kill $child $watch 2>/dev/null; exit 0' TERM INT
    wait $child; kill $watch 2>/dev/null
    """
    private func refreshSource() {
        let id = currentApp == Self.systemSource ? sourceBundleID : (currentApp == "Spotify" ? "com.spotify.client" : "com.apple.Music")
        let url = id.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        sourceIcon = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
        if currentApp != Self.systemSource { sourceName = currentApp == "Spotify" ? "Spotify" : "Music" }
        else { sourceName = url.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? "Now Playing" }
    }
    /// Assigns only real changes, so an unchanged field doesn't re-render every view that shows media.
    private func update<Value: Equatable>(_ key: ReferenceWritableKeyPath<MediaService, Value>, _ value: Value) {
        if self[keyPath: key] != value { self[keyPath: key] = value }
    }
    /// Album art is decoded off the main thread and downsampled to what the notch shows (at most ~140 pt @2x).
    nonisolated static func thumbnail(_ data: Data, maxPixels: Int = 320) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                          kCGImageSourceCreateThumbnailWithTransform: true,
                                                                          kCGImageSourceThumbnailMaxPixelSize: maxPixels] as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }
    func elapsed(at now: Date) -> Double {
        MediaProgress(duration: duration, position: position, playing: playing, sampledAt: sampledAt).elapsed(at: now)
    }
    /// Called every few seconds by Store; starts/stops the stream or polls AppleScript as needed.
    func update(enabled: Bool, app: String) async {
        guard enabled else { stopStream(); return }
        if helper == .unknown { await probeHelper() }
        if app == Self.systemSource, case .unavailable = helper {
            stopStream()
            await refresh(app: fallbackApp)
        } else if app == Self.systemSource {
            prepare(app: app)
            if stream?.isRunning != true { startStream() }
        } else {
            stopStream()
            await refresh(app: app)
        }
    }
    /// Header refresh: restart the Now Playing stream (or re-poll the chosen player).
    func reload(app: String) async {
        if app == Self.systemSource { stopStream(); streamRestarts = 0; error = nil; startStream() }
        else { await refresh(app: app) }
    }
    func openSource() {
        if currentApp == Self.systemSource {
            if let id = sourceBundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { NSWorkspace.shared.open(url) }
        } else { NSWorkspace.shared.open(URL(string: currentApp == "Spotify" ? "spotify:" : "music:")!) }
    }
    private func prepare(app: String) {
        guard currentApp != app else { return }
        generation = UUID(); busy = false; currentApp = app
        clearTrack(); error = nil
    }
    /// Drops a track that has stayed paused past the grace period (Settings > Media > Hide when paused).
    func expirePaused() {
        guard hasTrack, !playing, filter.expires(pausedSince: pausedSince) else { return }
        pausedDismissed = true
        clearTrack()
    }
    private func clearTrack() {
        title = "Nothing playing"
        artist = currentApp == Self.systemSource ? "Start playing something on your Mac" : "Open \(currentApp) to start listening"
        album = ""; hasTrack = false
        playing = false; duration = 0; position = 0; artwork = nil; artworkURL = nil; sourceBundleID = nil
    }

    // MARK: System Now Playing (MediaRemote adapter)
    private var adapterPaths: (script: String, framework: String)? {
        guard let resources = Bundle.main.resourceURL else { return nil }
        let script = resources.appendingPathComponent("mediaremote-adapter.pl").path
        let framework = resources.appendingPathComponent("MediaRemoteAdapter.framework").path
        guard FileManager.default.fileExists(atPath: script), FileManager.default.fileExists(atPath: framework) else { return nil }
        return (script, framework)
    }
    private func startStream() {
        guard let paths = adapterPaths else { error = "Now Playing helper is missing. Run the packaged app built by scripts/build.sh."; return }
        guard streamRestarts < 5 else {
            error = "Now Playing helper stopped repeatedly. Choose a specific player in Settings."
            helper = .unavailable("It stopped repeatedly."); return
        }
        let process = Process(); let pipe = Pipe()
        // A small watchdog ends the helper if OpenNotch exits without cleaning up (crash, force quit).
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", Self.watchdog,
                             "/usr/bin/perl", paths.script, paths.framework, "stream", "--debounce=150"]
        let lifeline = Pipe()
        process.standardInput = lifeline
        process.standardOutput = pipe; process.standardError = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            // End of stream: stop listening, or the handler keeps firing with empty reads.
            if data.isEmpty { handle.readabilityHandler = nil; return }
            Task { @MainActor in self?.receive(data) }
        }
        process.terminationHandler = { [weak self] finished in
            (finished.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
            Task { @MainActor in
                guard let self, self.stream === finished else { return }
                // Closing our end lets the watchdog's `cat` see end-of-file and exit too.
                try? self.streamLifeline?.fileHandleForWriting.close()
                self.stream = nil; self.streamLifeline = nil; self.streamRestarts += 1
            }
        }
        do { try process.run(); stream = process; streamLifeline = lifeline; streamStartedAt = Date(); streamBuffer = Data(); nowPlaying = [:]; error = nil }
        catch { self.error = "Could not start Now Playing: \(error.localizedDescription)" }
    }
    func stopStream() {
        guard let process = stream else { return }
        stream = nil
        (process.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
        if process.isRunning { process.terminate() }
        try? streamLifeline?.fileHandleForWriting.close(); streamLifeline = nil
    }
    private func receive(_ data: Data) {
        guard stream != nil, !data.isEmpty else { return }
        streamBuffer.append(data)
        // A line never ends (broken helper): drop the buffer rather than grow without limit.
        if streamBuffer.count > 8_000_000 { streamBuffer = Data(); return }
        while let newline = streamBuffer.firstIndex(of: 0x0A) {
            let line = streamBuffer[streamBuffer.startIndex..<newline]
            streamBuffer.removeSubrange(streamBuffer.startIndex...newline)
            guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let payload = object["payload"] as? [String: Any] else { continue }
            if (object["diff"] as? Bool) == true {
                for (key, value) in payload { if value is NSNull { nowPlaying.removeValue(forKey: key) } else { nowPlaying[key] = value } }
            } else { nowPlaying = payload }
            apply(nowPlaying)
        }
    }
    private func apply(_ info: [String: Any]) {
        // Forgive past restarts only once the helper has stayed up a while (not on its first message).
        if Date().timeIntervalSince(streamStartedAt) > 30 { streamRestarts = 0 }
        guard let name = info["title"] as? String, !name.isEmpty else { clearTrack(); return }
        let bundle = (info["parentApplicationBundleIdentifier"] as? String) ?? (info["bundleIdentifier"] as? String)
        let isPlaying = (info["playing"] as? Bool) ?? false
        if filter.hides(bundleID: bundle) || (!isPlaying && pausedDismissed) { clearTrack(); return }
        if isPlaying, let bundle { onSourcePlaying?(bundle) }
        update(\.title, name)
        update(\.artist, (info["artist"] as? String) ?? "")
        update(\.album, (info["album"] as? String) ?? "")
        update(\.hasTrack, true)
        update(\.playing, (info["playing"] as? Bool) ?? false)
        update(\.shuffleOn, ((info["shuffleMode"] as? Int) ?? 1) > 1)
        update(\.repeatMode, (info["repeatMode"] as? Int) ?? 1)
        let length = (info["duration"] as? Double) ?? 0
        update(\.duration, length.isFinite ? max(0, length) : 0)
        var offset = (info["elapsedTime"] as? Double) ?? 0
        // elapsedTime is measured at `timestamp`; advance it to now while playing.
        if playing, let stamp = info["timestamp"] as? String, let date = Self.timestampFormatter.date(from: stamp) {
            offset += max(0, Date().timeIntervalSince(date)) * ((info["playbackRate"] as? Double) ?? 1)
        }
        update(\.position, offset.isFinite ? min(duration > 0 ? duration : offset, max(0, offset)) : 0)
        sampledAt = Date()
        update(\.sourceBundleID, (info["parentApplicationBundleIdentifier"] as? String) ?? (info["bundleIdentifier"] as? String))
        if let encoded = info["artworkData"] as? String {
            let key = "data:\(encoded.count):\(encoded.hashValue)"
            if key != artworkURL {
                artworkURL = key
                Task {
                    let image = await Task.detached(priority: .utility) { Data(base64Encoded: encoded).flatMap { MediaService.thumbnail($0) } }.value
                    if self.artworkURL == key { self.artwork = image }
                }
            }
        } else if artworkURL != nil { artwork = nil; artworkURL = nil }
        update(\.error, nil)
    }
    @discardableResult private func send(_ arguments: [String]) async -> Bool {
        guard let paths = adapterPaths else { return false }
        controlling = true; defer { controlling = false }
        do { _ = try await Command.run("/usr/bin/perl", [paths.script, paths.framework] + arguments, timeout: 5); return true }
        catch { self.error = error.localizedDescription; return false }
    }

    // MARK: Music / Spotify AppleScript
    func refresh(app: String) async {
        prepare(app: app)
        guard !busy, !controlling else { return }
        let request = generation
        busy = true; defer { if generation == request { busy = false } }
        let bundle = app == "Spotify" ? "com.spotify.client" : "com.apple.Music"
        guard NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first != nil else {
            clearTrack(); error = nil; return
        }
        let script: String
        if app == "Spotify" {
            script = """
            tell application "Spotify"
              if player state is stopped then return ""
              return (name of current track) & (ASCII character 30) & (artist of current track) & (ASCII character 30) & (player state as string) & (ASCII character 30) & (duration of current track as string) & (ASCII character 30) & (player position as string) & (ASCII character 30) & (shuffling as string) & (ASCII character 30) & (repeating as string) & (ASCII character 30) & (artwork url of current track)
            end tell
            """
        } else {
            script = """
            tell application "Music"
              if player state is stopped then return ""
              return (name of current track) & (ASCII character 30) & (artist of current track) & (ASCII character 30) & (player state as string) & (ASCII character 30) & (duration of current track as string) & (ASCII character 30) & (player position as string) & (ASCII character 30) & (shuffle enabled as string) & (ASCII character 30) & (song repeat as string)
            end tell
            """
        }
        do {
            let result = try await Command.run("/usr/bin/osascript", ["-e", script], timeout: 60)
            guard generation == request else { return }
            let parts = result.components(separatedBy: "\u{1E}")
            guard parts.count >= 5 else { clearTrack(); error = nil; return }
            let nowPlaying = parts[2] == "playing"
            if !nowPlaying && pausedDismissed { clearTrack(); return }
            title = parts[0]; artist = parts[1]; album = ""; hasTrack = true; playing = nowPlaying
            let length = (Double(parts[3]) ?? 0) / (app == "Spotify" ? 1000 : 1)
            let offset = Double(parts[4]) ?? 0
            duration = length.isFinite ? max(0, length) : 0
            position = offset.isFinite ? min(duration, max(0, offset)) : 0
            sampledAt = Date(); error = nil
            // Read back from the player, so a failed toggle never shows a state the player isn't in.
            if parts.count > 6 {
                shuffleOn = parts[5] == "true"
                repeatMode = Self.repeatMode(parts[6])
            }
            if app == "Spotify", parts.count > 7, parts[7] != artworkURL, let url = URL(string: parts[7]), url.scheme == "https" {
                artworkURL = parts[7]; artwork = nil
                var artworkRequest = URLRequest(url: url); artworkRequest.timeoutInterval = 10
                do {
                    let (data, _) = try await URLSession.shared.data(for: artworkRequest)
                    guard generation == request, currentApp == app else { return }
                    artwork = NSImage(data: data)
                } catch { if generation == request { artwork = nil; artworkURL = nil } }
            } else if app != "Spotify" {
                // Apple Music: fetch the cover once per track (a separate call, so polling stays light).
                let key = parts[0] + "\u{1E}" + parts[1]
                if key != artworkURL {
                    artworkURL = key; artwork = nil
                    let output = (try? await Command.run("/usr/bin/osascript", ["-e", "tell application \"Music\" to get raw data of artwork 1 of current track"], timeout: 10)) ?? ""
                    guard generation == request, currentApp == app, artworkURL == key else { return }
                    if let data = MediaArtworkParser.data(fromAppleScript: output) {
                        let image = await Task.detached(priority: .utility) { MediaService.thumbnail(data) }.value
                        if generation == request, artworkURL == key { artwork = image }
                    }
                }
            }
        } catch { if generation == request { self.error = "Could not read \(app). Check Privacy & Security → Automation. \(error.localizedDescription)" } }
    }
    func control(_ action: String, app: String) async {
        guard let id = ["playpause": "2", "next track": "4", "previous track": "5", "shuffle": "6", "repeat": "7"][action] else { return }
        if app == Self.systemSource {
            // The stream reports the new mode shortly; reflect the tap right away (only if it was sent).
            guard await send(["send", id]) else { return }
            if action == "shuffle" { shuffleOn.toggle() } else if action == "repeat" { repeatMode = repeatMode >= 3 ? 1 : repeatMode + 1 }
            return
        }
        let script: String
        switch action {
        case "shuffle": script = app == "Spotify" ? "set shuffling to not shuffling" : "set shuffle enabled to not shuffle enabled"
        case "repeat": script = app == "Spotify" ? "set repeating to not repeating" : "set song repeat to (item (((song repeat is off) as integer) + 1) of {off, all})"
        default: script = action
        }
        // execute refreshes afterwards, which reads the new shuffle and repeat state back.
        await execute(script, app: app)
    }
    /// AppleScript repeat state as MediaRemote's mode: Music says off/one/all, Spotify true/false.
    static func repeatMode(_ value: String) -> Int {
        switch value { case "one": return 2; case "all", "true": return 3; default: return 1 }
    }
    func seek(to seconds: Double, app: String) async {
        guard seconds.isFinite, duration > 0 else { return }
        let target = min(duration, max(0, seconds))
        if app == Self.systemSource {
            await send(["seek", String(Int(target * 1_000_000))])
            position = target; sampledAt = Date(); return
        }
        await execute("set player position to \(Int(min(duration, max(0, seconds))))", app: app)
    }
    private func execute(_ action: String, app: String) async {
        guard !controlling else { return }
        prepare(app: app)
        generation = UUID(); busy = false; controlling = true
        let request = generation
        let name = app == "Spotify" ? "Spotify" : "Music"
        do {
            _ = try await Command.run("/usr/bin/osascript", ["-e", "tell application \"\(name)\" to \(action)"])
            controlling = false
            if generation == request { await refresh(app: app) }
        } catch { controlling = false; if generation == request { self.error = error.localizedDescription } }
    }
}
