import Foundation
import NotchCore

/// Synced lyrics for the current song from LRCLIB (free, no account). Only used when "Show Lyrics" is on: each new
/// song sends its artist, title, album and length to lrclib.net, once. Results, including "none found", are kept for the session.
@MainActor final class LyricsService: ObservableObject {
    enum Phase: Equatable { case idle, loading, ready, none }
    @Published private(set) var lines: [LyricLine] = []
    @Published private(set) var phase = Phase.idle
    private var cache: [String: [LyricLine]] = [:]
    private var current = ""

    /// Loads the lyrics for a song (no-op if they are already showing or cached).
    func load(title: String, artist: String, album: String, duration: Double) async {
        let key = "\(title)\u{1F}\(artist)\u{1F}\(Int(duration))"
        guard key != current else { return }
        current = key
        if let cached = cache[key] { lines = cached; phase = cached.isEmpty ? .none : .ready; return }
        lines = []
        guard let url = Lyrics.lookupURL(title: title, artist: artist, album: album, duration: duration) else { phase = .none; return }
        phase = .loading
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("OpenNotch/\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0") (https://github.com/Tf11-06/OpenNotch)", forHTTPHeaderField: "User-Agent")
        var result: [LyricLine] = []
        if let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200,
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { result = Lyrics.syncedLyrics(from: json) }
        cache[key] = result
        if cache.count > 40 { cache.removeValue(forKey: cache.keys.first { $0 != key } ?? "") }
        guard current == key else { return }   // the song changed while the lookup ran
        lines = result; phase = result.isEmpty ? .none : .ready
    }
    /// Fixture data for the capture gallery.
    func loadPreview(_ preview: [LyricLine]) { lines = preview; phase = .ready }
    func clear() { current = ""; lines = []; phase = .idle }
}
