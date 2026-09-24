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
@MainActor final class MediaService: ObservableObject {
    @Published var title = "Nothing playing"
    @Published var artist = "Connect Music or Spotify in Settings"
    @Published var playing = false
    @Published var duration: Double = 0
    @Published var position: Double = 0
    @Published var artwork: NSImage?
    @Published var error: String?
    @Published private(set) var controlling = false
    private var busy = false
    private var artworkURL: String?
    private var sampledAt = Date()
    private var currentApp = ""
    private var generation = UUID()
    func elapsed(at now: Date) -> Double {
        MediaProgress(duration: duration, position: position, playing: playing, sampledAt: sampledAt).elapsed(at: now)
    }
    private func prepare(app: String) {
        guard currentApp != app else { return }
        generation = UUID(); busy = false; currentApp = app
        clearTrack(); error = nil
    }
    private func clearTrack() {
        title = "Nothing playing"; artist = "Open \(currentApp) to start listening"
        playing = false; duration = 0; position = 0; artwork = nil; artworkURL = nil
    }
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
              return (name of current track) & (ASCII character 30) & (artist of current track) & (ASCII character 30) & (player state as string) & (ASCII character 30) & (duration of current track as string) & (ASCII character 30) & (player position as string) & (ASCII character 30) & (artwork url of current track)
            end tell
            """
        } else {
            script = """
            tell application "Music"
              if player state is stopped then return ""
              return (name of current track) & (ASCII character 30) & (artist of current track) & (ASCII character 30) & (player state as string) & (ASCII character 30) & (duration of current track as string) & (ASCII character 30) & (player position as string)
            end tell
            """
        }
        do {
            let result = try await Command.run("/usr/bin/osascript", ["-e", script], timeout: 60)
            guard generation == request else { return }
            let parts = result.components(separatedBy: "\u{1E}")
            guard parts.count >= 5 else { clearTrack(); error = nil; return }
            title = parts[0]; artist = parts[1]; playing = parts[2] == "playing"
            let length = (Double(parts[3]) ?? 0) / (app == "Spotify" ? 1000 : 1)
            let offset = Double(parts[4]) ?? 0
            duration = length.isFinite ? max(0, length) : 0
            position = offset.isFinite ? min(duration, max(0, offset)) : 0
            sampledAt = Date(); error = nil
            if app == "Spotify", parts.count > 5, parts[5] != artworkURL, let url = URL(string: parts[5]), url.scheme == "https" {
                artworkURL = parts[5]; artwork = nil
                var artworkRequest = URLRequest(url: url); artworkRequest.timeoutInterval = 10
                do {
                    let (data, _) = try await URLSession.shared.data(for: artworkRequest)
                    guard generation == request, currentApp == app else { return }
                    artwork = NSImage(data: data)
                } catch { if generation == request { artwork = nil; artworkURL = nil } }
            } else if app != "Spotify" { artwork = nil; artworkURL = nil }
        } catch { if generation == request { self.error = "Could not read \(app). Check Privacy & Security → Automation. \(error.localizedDescription)" } }
    }
    func control(_ action: String, app: String) async {
        guard ["playpause", "next track", "previous track"].contains(action) else { return }
        await execute(action, app: app)
    }
    func seek(to seconds: Double, app: String) async {
        guard seconds.isFinite, duration > 0 else { return }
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
