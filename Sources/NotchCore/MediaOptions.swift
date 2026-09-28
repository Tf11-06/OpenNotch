import Foundation

/// Which media the notch shows: apps you silenced, and whether a long-paused track goes away.
public struct MediaFilter: Equatable {
    public var hiddenApps: Set<String>
    public var hideWhenPaused: Bool
    /// Seconds paused before the track disappears (when hide-when-paused is on).
    public static let pausedGrace: TimeInterval = 60
    public init(hiddenApps: Set<String> = [], hideWhenPaused: Bool = false) {
        self.hiddenApps = hiddenApps; self.hideWhenPaused = hideWhenPaused
    }
    public func hides(bundleID: String?) -> Bool { bundleID.map(hiddenApps.contains) ?? false }
    /// A paused track is dropped once it has been paused longer than the grace period.
    public func expires(pausedSince: Date?, now: Date = Date()) -> Bool {
        guard hideWhenPaused, let pausedSince else { return false }
        return now.timeIntervalSince(pausedSince) >= Self.pausedGrace
    }
    /// Apps to list in Settings: silenced ones first (so they can be turned back on), then apps seen playing.
    public static func listedApps(hidden: [String], seen: [String]) -> [String] {
        var result: [String] = []
        for id in hidden + seen where !result.contains(id) { result.append(id) }
        return result
    }
    public static let seenLimit = 12
    /// Newest first, no duplicates, capped.
    public static func remember(_ bundleID: String, in seen: [String]) -> [String] {
        Array(([bundleID] + seen.filter { $0 != bundleID }).prefix(seenLimit))
    }
}

public enum MediaArtworkParser {
    /// Bytes from AppleScript's printed raw data, `«data rdat89504E47…»` (osascript prints binary that way).
    public static func data(fromAppleScript output: String) -> Data? {
        guard let open = output.range(of: "«data "), let close = output.range(of: "»", range: open.upperBound..<output.endIndex) else { return nil }
        let body = output[open.upperBound..<close.lowerBound].dropFirst(4)   // four-character type code
        guard !body.isEmpty, body.count % 2 == 0 else { return nil }
        var bytes = [UInt8](); bytes.reserveCapacity(body.count / 2)
        var index = body.startIndex
        while index < body.endIndex {
            let next = body.index(index, offsetBy: 2)
            guard let byte = UInt8(body[index..<next], radix: 16) else { return nil }
            bytes.append(byte); index = next
        }
        return Data(bytes)
    }
}
