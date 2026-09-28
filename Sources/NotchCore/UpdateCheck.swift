import Foundation

/// A version like 0.5.3 (a leading "v" is fine). Compared part by part as numbers.
public struct AppVersion: Comparable, Equatable, CustomStringConvertible {
    public let parts: [Int]
    public init?(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces).drop { $0 == "v" || $0 == "V" }
        // Ignore a pre-release or build suffix ("0.6.0-beta.1", "0.6.0+12").
        let core = trimmed.split(whereSeparator: { $0 == "-" || $0 == "+" }).first ?? ""
        let numbers = core.split(separator: ".").map { Int($0) }
        guard !numbers.isEmpty, numbers.allSatisfy({ $0 != nil }) else { return nil }
        parts = numbers.compactMap { $0 }
    }
    public var description: String { parts.map(String.init).joined(separator: ".") }
    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        for index in 0..<max(lhs.parts.count, rhs.parts.count) {
            let a = index < lhs.parts.count ? lhs.parts[index] : 0, b = index < rhs.parts.count ? rhs.parts[index] : 0
            if a != b { return a < b }
        }
        return false
    }
}

/// The optional update check (off by default): once a day it asks GitHub for the newest release. Nothing else is sent.
public enum UpdateCheck {
    public static let interval: TimeInterval = 24 * 3600
    public static let endpoint = URL(string: "https://api.github.com/repos/Tf11-06/OpenNotch/releases/latest")!

    public struct Release: Equatable {
        public var version: AppVersion
        public var name: String
        public var url: URL
    }
    public enum Outcome: Equatable { case upToDate(String), available(Release), noRelease, failed }

    /// Reads GitHub's "latest release" JSON. Drafts and pre-releases are never offered.
    public static func parse(_ json: [String: Any]) -> Release? {
        guard (json["draft"] as? Bool) != true, (json["prerelease"] as? Bool) != true,
              let tag = json["tag_name"] as? String, let version = AppVersion(tag),
              let page = json["html_url"] as? String, let url = URL(string: page), url.scheme == "https", url.host == "github.com" else { return nil }
        return Release(version: version, name: (json["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "OpenNotch \(version)", url: url)
    }
    public static func outcome(json: [String: Any]?, statusCode: Int, current: String) -> Outcome {
        if statusCode == 404 { return .noRelease }
        guard (200..<300).contains(statusCode), let json, let release = parse(json), let installed = AppVersion(current) else { return .failed }
        return release.version > installed ? .available(release) : .upToDate(installed.description)
    }
    /// A check is due when none has run yet, or the last one is over a day old (or the clock went backwards).
    public static func due(last: Date?, now: Date = Date()) -> Bool {
        guard let last else { return true }
        return now.timeIntervalSince(last) >= interval || last > now
    }
}
