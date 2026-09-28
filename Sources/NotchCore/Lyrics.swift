import Foundation

/// One timed line of synced lyrics.
public struct LyricLine: Equatable {
    public var time: Double
    public var text: String
    public init(time: Double, text: String) { self.time = time; self.text = text }
}

/// Parses and follows synced lyrics in LRC format (`[01:23.45] words`), as served by LRCLIB.
public enum Lyrics {
    /// Lines sorted by time. A line with several timestamps (a repeated chorus) appears once per timestamp;
    /// `[ti:]`, `[ar:]` and similar tags are skipped, and `[offset:+250]` (milliseconds) shifts every time.
    public static func parse(_ lrc: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        var offset = 0.0
        for raw in lrc.split(whereSeparator: \.isNewline) {
            var rest = Substring(raw.trimmingCharacters(in: .whitespaces))
            var times: [Double] = []
            while rest.first == "[", let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                if let seconds = timestamp(tag) { times.append(seconds) }
                else if tag.lowercased().hasPrefix("offset:"), let ms = Double(tag.dropFirst(7).trimmingCharacters(in: .whitespaces)) { offset = ms / 1000 }
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            for time in times { lines.append(LyricLine(time: time, text: text)) }
        }
        // The offset tag says how much sooner lyrics should show (positive = earlier), as most players apply it.
        return lines.map { LyricLine(time: max(0, $0.time - offset), text: $0.text) }.sorted { $0.time < $1.time }
    }
    /// `mm:ss`, `mm:ss.xx` or `mm:ss:xx` (minutes may exceed 59).
    static func timestamp(_ tag: Substring) -> Double? {
        let parts = tag.split(whereSeparator: { $0 == ":" || $0 == "." })
        guard parts.count >= 2, parts.count <= 3, let minutes = Double(parts[0]), let seconds = Double(parts[1]) else { return nil }
        var fraction = 0.0
        if parts.count == 3 {
            guard let digits = Double(parts[2]) else { return nil }
            fraction = digits / pow(10, Double(parts[2].count))
        }
        return minutes * 60 + seconds + fraction
    }
    /// The index of the line being sung at `position` (nil before the first line).
    public static func currentIndex(in lines: [LyricLine], at position: Double) -> Int? {
        guard let first = lines.first, position >= first.time else { return nil }
        var low = 0, high = lines.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lines[mid].time <= position { low = mid } else { high = mid - 1 }
        }
        return low
    }
    /// What to show: the current line, and the next one that has words.
    public static func window(in lines: [LyricLine], at position: Double) -> (current: String, next: String?) {
        guard let index = currentIndex(in: lines, at: position) else { return ("", lines.first(where: { !$0.text.isEmpty })?.text) }
        let next = lines[(index + 1)...].first(where: { !$0.text.isEmpty })?.text
        return (lines[index].text, next)
    }

    /// LRCLIB's exact-match lookup. Artist, title and length are the only things sent.
    public static func lookupURL(title: String, artist: String, album: String, duration: Double) -> URL? {
        guard !title.isEmpty, !artist.isEmpty, duration.isFinite, duration > 0 else { return nil }
        var parts = URLComponents(string: "https://lrclib.net/api/get")
        parts?.queryItems = [URLQueryItem(name: "track_name", value: title), URLQueryItem(name: "artist_name", value: artist),
                             URLQueryItem(name: "album_name", value: album), URLQueryItem(name: "duration", value: String(Int(duration.rounded())))]
        return parts?.url
    }
    public static func syncedLyrics(from json: [String: Any]) -> [LyricLine] {
        guard let lrc = json["syncedLyrics"] as? String else { return [] }
        return parse(lrc)
    }
}
