import AppKit
import WebKit
import NotchCore

enum ClaudeWebError: Error { case signedOut, blocked, unavailable }

/// Reads the numbers on the Claude app's usage page (5-hour, weekly, per-model weekly, credits) from claude.ai.
/// This is NOT an official API: Anthropic does not document it and may change it, so every failure is handled and
/// shown quietly. It is opt-in, uses only the user's own session cookie (kept in the Keychain), only ever talks to
/// claude.ai, and refuses redirects so the cookie cannot be sent anywhere else.
enum ClaudeWebUsage {
    static let account = "claude-web-session"
    private static let host = "claude.ai"
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 15
        return URLSession(configuration: configuration)
    }()
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }

    static func fetch(sessionKey: String) async throws -> AgentUsage {
        // The key is only ever used if it still looks like a session cookie.
        guard let key = UsageLimits.claudeSessionKey(fromPasted: sessionKey) else { throw ClaudeWebError.signedOut }
        guard let org = UsageLimits.parseClaudeOrganizationID(try await get("/api/organizations", key: key)) else { throw ClaudeWebError.unavailable }
        guard org.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else { throw ClaudeWebError.unavailable }
        guard let usage = UsageLimits.parseClaudeWeb(usage: try await get("/api/organizations/\(org)/usage", key: key)) else { throw ClaudeWebError.unavailable }
        return usage
    }

    private static func get(_ path: String, key: String) async throws -> Data {
        guard let url = URL(string: "https://\(host)\(path)"), url.host == host else { throw ClaudeWebError.unavailable }
        var request = URLRequest(url: url)
        request.setValue("sessionKey=\(key)", forHTTPHeaderField: "Cookie")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("OpenNotch", forHTTPHeaderField: "User-Agent")
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request, delegate: NoRedirects()) } catch { throw ClaudeWebError.unavailable }
        guard let http = response as? HTTPURLResponse else { throw ClaudeWebError.unavailable }
        switch http.statusCode {
        case 200: return data
        case 401: throw ClaudeWebError.signedOut
        // Cloudflare answers a challenge with 403 and a `cf-mitigated` header; a plain 403 means the session is not valid.
        case 403: throw http.value(forHTTPHeaderField: "cf-mitigated") != nil ? ClaudeWebError.blocked : ClaudeWebError.signedOut
        case 429: throw ClaudeWebError.blocked
        default: throw ClaudeWebError.unavailable
        }
    }
}

/// A small window that opens claude.ai so the user signs in themselves. It uses a throwaway web view (nothing is
/// kept in it) and only watches for the `sessionKey` cookie, which is handed back once and then the window closes.
@MainActor final class ClaudeSignIn: NSObject, WKHTTPCookieStoreObserver, NSWindowDelegate {
    private let webView: WKWebView
    private var window: NSWindow?
    private var onKey: ((String) -> Void)?
    private var finished = false

    init(onKey: @escaping (String) -> Void) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 480, height: 720), configuration: configuration)
        self.onKey = onKey
        super.init()
        configuration.websiteDataStore.httpCookieStore.add(self)
    }
    func show() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 720), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = loc("Sign in to claude.ai")
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = webView
        window.center()
        self.window = window
        if let url = URL(string: "https://claude.ai/login") { webView.load(URLRequest(url: url)) }
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
    func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
        Task { @MainActor in
            let cookies = await cookieStore.allCookies()
            guard !finished,
                  let cookie = cookies.first(where: { $0.name == "sessionKey" && ($0.domain == "claude.ai" || $0.domain == ".claude.ai") }),
                  let key = UsageLimits.claudeSessionKey(fromPasted: cookie.value) else { return }
            finished = true
            onKey?(key); onKey = nil
            window?.close()
        }
    }
    func windowWillClose(_ notification: Notification) {
        webView.configuration.websiteDataStore.httpCookieStore.remove(self)
        onKey = nil
    }
}
