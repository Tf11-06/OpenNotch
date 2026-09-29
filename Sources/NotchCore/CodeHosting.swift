import Foundation

public enum CodeHost: String, Codable, CaseIterable, Identifiable {
    case github, gitlab, bitbucket, jira
    public var id: String { rawValue }
    public var title: String {
        switch self { case .github: return "GitHub"; case .gitlab: return "GitLab"; case .bitbucket: return "Bitbucket"; case .jira: return "Jira" }
    }
    public var symbol: String { self == .jira ? "checkmark.square" : "arrow.triangle.pull" }
    /// What the name field takes.
    public var namePlaceholder: String {
        switch self {
        case .github: return "owner/repository"
        case .gitlab: return "group/project"
        case .bitbucket: return "workspace/repository"
        case .jira: return "Project key (optional)"
        }
    }
    /// Self-hosted GitLab and Jira Cloud/Server need an address; the others are fixed.
    public var needsBaseURL: Bool { self == .gitlab || self == .jira }
    public var credentialHint: String {
        switch self {
        case .github: return "A fine-grained token with read-only Pull requests access."
        case .gitlab: return "A personal access token with read_api."
        case .bitbucket: return "username:app-password (Pull requests: Read)."
        case .jira: return "email:api-token (from id.atlassian.com)."
        }
    }
}

/// One place to list from: a repository or project on a host (Jira: a project key, or blank for everything assigned).
public struct CodeSource: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var host: CodeHost
    public var name: String
    /// https://gitlab.example.com or https://yourteam.atlassian.net; nil uses gitlab.com.
    public var baseURL: String?
    public init(host: CodeHost, name: String, baseURL: String? = nil, id: UUID = UUID()) { self.id = id; self.host = host; self.name = name; self.baseURL = baseURL }
    /// The single repository from before sources existed keeps one identity, so editing it in Settings finds it again.
    public static let legacyID = UUID(uuidString: "00000000-0000-0000-0000-00000000C0DE")!

    public var label: String { name.isEmpty ? host.title : name }
    /// The Keychain account that holds this source's credential. GitHub and Bitbucket have one origin each; GitLab
    /// and Jira are per address, so a self-hosted server never receives the token for another one.
    public var credentialAccount: String {
        switch host {
        case .github, .bitbucket: return host.rawValue
        case .gitlab:
            let origin = CodeHosting.baseURL(baseURL, default: "https://gitlab.com")?.host ?? "invalid"
            return origin == "gitlab.com" ? "gitlab" : "gitlab@\(origin)"
        case .jira: return "jira@\(CodeHosting.baseURL(baseURL, default: nil)?.host ?? "invalid")"
        }
    }
    /// What to call that credential in Settings.
    public var credentialTitle: String {
        switch host {
        case .github, .bitbucket: return host.title
        case .gitlab: return credentialAccount == "gitlab" ? "GitLab" : "GitLab (\(CodeHosting.baseURL(baseURL, default: "https://gitlab.com")?.host ?? "?"))"
        case .jira: return "Jira (\(CodeHosting.baseURL(baseURL, default: nil)?.host ?? "?"))"
        }
    }
    public var isValid: Bool {
        switch host {
        case .github, .bitbucket: return CodeHosting.isRepoPath(name)
        case .gitlab: return CodeHosting.isRepoPath(name, minParts: 2, maxParts: 8)
        case .jira: return CodeHosting.baseURL(baseURL, default: nil) != nil && (name.isEmpty || name.range(of: "^[A-Za-z][A-Za-z0-9_]{1,19}$", options: .regularExpression) != nil)
        }
    }
}

public struct CodeItem: Identifiable, Equatable {
    public var id: String
    /// "#42", "!7" or "PROJ-12".
    public var reference: String
    public var title: String
    public var author: String
    public var url: URL
    public var draft = false
    /// Reviewer logins (Jira: the assignee). Used by the "review requested" filter.
    public var reviewers: [String] = []
    public var status: String?
    public var source: String
    /// The credential account of the source it came from (whose "me" applies to it).
    public var account = ""
    public init(id: String, reference: String, title: String, author: String, url: URL, draft: Bool = false, reviewers: [String] = [], status: String? = nil, source: String, account: String = "") {
        self.id = id; self.reference = reference; self.title = title; self.author = author; self.url = url
        self.draft = draft; self.reviewers = reviewers; self.status = status; self.source = source; self.account = account
    }
}

public enum CodeFilter: String, Codable, CaseIterable, Identifiable {
    case all, review, mine
    public var id: String { rawValue }
    public var title: String {
        switch self { case .all: return loc("All"); case .review: return loc("Review requested"); case .mine: return loc("Mine") }
    }
}

public enum CodeHosting {
    public static func isRepoPath(_ text: String, minParts: Int = 2, maxParts: Int = 2) -> Bool {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        return (minParts...maxParts).contains(parts.count) && parts.allSatisfy { $0.range(of: "^[A-Za-z0-9_.-]+$", options: .regularExpression) != nil }
    }
    /// A clean https origin, or the default (nil if there is none). Never http, never a path or credentials.
    public static func baseURL(_ text: String?, default fallback: String?) -> URL? {
        var raw = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty { raw = fallback ?? "" }
        if !raw.isEmpty, !raw.contains("://") { raw = "https://" + raw }
        guard let url = URL(string: raw), url.scheme == "https", let host = url.host, !host.isEmpty, url.user == nil,
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        parts.path = ""; parts.query = nil; parts.fragment = nil
        return parts.url
    }
    public static func escapePath(_ path: String) -> String {
        path.split(separator: "/").map { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }.joined(separator: "%2F")
    }

    /// The request to list a source's open items, without credentials (the caller adds those).
    public static func listURL(for source: CodeSource) -> URL? {
        switch source.host {
        case .github: return URL(string: "https://api.github.com/repos/\(source.name)/pulls?state=open&per_page=50")
        case .gitlab:
            guard let base = baseURL(source.baseURL, default: "https://gitlab.com") else { return nil }
            return URL(string: "\(base.absoluteString)/api/v4/projects/\(escapePath(source.name))/merge_requests?state=opened&per_page=50")
        case .bitbucket: return URL(string: "https://api.bitbucket.org/2.0/repositories/\(source.name)/pullrequests?state=OPEN&pagelen=50")
        case .jira:
            guard let base = baseURL(source.baseURL, default: nil) else { return nil }
            var jql = "assignee = currentUser() AND resolution = Unresolved"
            if !source.name.isEmpty { jql += " AND project = \(source.name.uppercased())" }
            jql += " ORDER BY updated DESC"
            var parts = URLComponents(string: "\(base.absoluteString)/rest/api/3/search/jql")!
            parts.queryItems = [URLQueryItem(name: "jql", value: jql), URLQueryItem(name: "fields", value: "summary,status,assignee"), URLQueryItem(name: "maxResults", value: "50")]
            return parts.url
        }
    }
    /// Who the credential belongs to (to know which reviews are "mine").
    public static func userURL(for source: CodeSource) -> URL? {
        switch source.host {
        case .github: return URL(string: "https://api.github.com/user")
        case .gitlab: return baseURL(source.baseURL, default: "https://gitlab.com").flatMap { URL(string: "\($0.absoluteString)/api/v4/user") }
        case .bitbucket: return URL(string: "https://api.bitbucket.org/2.0/user")
        case .jira: return baseURL(source.baseURL, default: nil).flatMap { URL(string: "\($0.absoluteString)/rest/api/3/myself") }
        }
    }
    public static func authorization(for host: CodeHost, credential: String) -> [String: String] {
        guard !credential.isEmpty else { return [:] }
        switch host {
        case .github: return ["Authorization": "Bearer \(credential)"]
        case .gitlab: return ["PRIVATE-TOKEN": credential]
        case .bitbucket, .jira: return ["Authorization": "Basic " + Data(credential.utf8).base64EncodedString()]
        }
    }

    // MARK: Parsing (every link is checked against the host it came from)

    private static func objects(_ data: Data, key: String? = nil) -> [[String: Any]]? {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return nil }
        if let key { return (json as? [String: Any])?[key] as? [[String: Any]] }
        return json as? [[String: Any]]
    }
    public static func parseGitHub(_ data: Data, source: CodeSource) -> [CodeItem]? {
        objects(data)?.compactMap {
            guard let number = $0["number"] as? Int, let title = $0["title"] as? String, let link = $0["html_url"] as? String,
                  let url = URL(string: link), url.scheme == "https", url.host == "github.com" else { return nil }
            let reviewers = ($0["requested_reviewers"] as? [[String: Any]])?.compactMap { $0["login"] as? String } ?? []
            return CodeItem(id: "gh-\(source.name)-\(number)", reference: "#\(number)", title: title, author: (($0["user"] as? [String: Any])?["login"] as? String) ?? "",
                            url: url, draft: ($0["draft"] as? Bool) ?? false, reviewers: reviewers, source: source.label, account: source.credentialAccount)
        }
    }
    public static func parseGitLab(_ data: Data, source: CodeSource) -> [CodeItem]? {
        guard let base = baseURL(source.baseURL, default: "https://gitlab.com") else { return nil }
        return objects(data)?.compactMap {
            guard let iid = $0["iid"] as? Int, let title = $0["title"] as? String, let link = $0["web_url"] as? String,
                  let url = URL(string: link), url.scheme == "https", url.host == base.host else { return nil }
            let reviewers = ($0["reviewers"] as? [[String: Any]])?.compactMap { $0["username"] as? String } ?? []
            return CodeItem(id: "gl-\(source.name)-\(iid)", reference: "!\(iid)", title: title, author: (($0["author"] as? [String: Any])?["username"] as? String) ?? "",
                            url: url, draft: ($0["draft"] as? Bool) ?? ($0["work_in_progress"] as? Bool) ?? false, reviewers: reviewers, source: source.label, account: source.credentialAccount)
        }
    }
    public static func parseBitbucket(_ data: Data, source: CodeSource) -> [CodeItem]? {
        objects(data, key: "values")?.compactMap {
            guard let id = $0["id"] as? Int, let title = $0["title"] as? String,
                  let link = (((($0["links"] as? [String: Any])?["html"]) as? [String: Any])?["href"]) as? String,
                  let url = URL(string: link), url.scheme == "https", url.host == "bitbucket.org" else { return nil }
            let author = (($0["author"] as? [String: Any])?["nickname"] as? String) ?? (($0["author"] as? [String: Any])?["display_name"] as? String) ?? ""
            let reviewers = ($0["reviewers"] as? [[String: Any]])?.compactMap { ($0["nickname"] as? String) ?? ($0["display_name"] as? String) } ?? []
            return CodeItem(id: "bb-\(source.name)-\(id)", reference: "#\(id)", title: title, author: author, url: url, reviewers: reviewers, source: source.label, account: source.credentialAccount)
        }
    }
    public static func parseJira(_ data: Data, source: CodeSource) -> [CodeItem]? {
        guard let base = baseURL(source.baseURL, default: nil) else { return nil }
        return objects(data, key: "issues")?.compactMap {
            guard let key = $0["key"] as? String, key.range(of: "^[A-Z][A-Z0-9_]+-[0-9]+$", options: .regularExpression) != nil,
                  let fields = $0["fields"] as? [String: Any], let title = fields["summary"] as? String,
                  let url = URL(string: "\(base.absoluteString)/browse/\(key)") else { return nil }
            let me = (fields["assignee"] as? [String: Any])?["displayName"] as? String ?? ""
            return CodeItem(id: "jira-\(key)", reference: key, title: title, author: me, url: url,
                            status: ((fields["status"] as? [String: Any])?["name"] as? String), source: source.label, account: source.credentialAccount)
        }
    }
    public static func parse(_ data: Data, source: CodeSource) -> [CodeItem]? {
        switch source.host {
        case .github: return parseGitHub(data, source: source)
        case .gitlab: return parseGitLab(data, source: source)
        case .bitbucket: return parseBitbucket(data, source: source)
        case .jira: return parseJira(data, source: source)
        }
    }
    /// The login/username/display name in a `userURL` response.
    public static func parseUser(_ data: Data, host: CodeHost) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        switch host {
        case .github: return json["login"] as? String
        case .gitlab: return json["username"] as? String
        case .bitbucket: return (json["nickname"] as? String) ?? (json["display_name"] as? String)
        case .jira: return json["displayName"] as? String
        }
    }

    /// `users` maps a credential account to the name it signs in as; items from an account with no known user are
    /// left out of the "Review requested" and "Mine" filters (and shown under All).
    public static func filter(_ items: [CodeItem], _ filter: CodeFilter, users: [String: String]) -> [CodeItem] {
        guard filter != .all else { return items }
        return items.filter { item in
            guard let me = users[item.account]?.lowercased(), !me.isEmpty else { return false }
            switch filter {
            case .all: return true
            case .review: return item.reviewers.contains { $0.lowercased() == me }
            case .mine: return item.author.lowercased() == me
            }
        }
    }
}

extension Preferences {
    /// The configured sources; the old single "owner/repository" field counts as a GitHub source until sources are set.
    public var effectiveCodeSources: [CodeSource] {
        if let codeSources { return codeSources }
        let legacy = repository.trimmingCharacters(in: .whitespacesAndNewlines)
        return legacy.isEmpty ? [] : [CodeSource(host: .github, name: legacy, id: CodeSource.legacyID)]
    }
}
