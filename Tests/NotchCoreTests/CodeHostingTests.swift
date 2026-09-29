import XCTest
@testable import NotchCore

final class CodeHostingTests: XCTestCase {
    func data(_ text: String) -> Data { Data(text.utf8) }
    func testGitHub() {
        let source = CodeSource(host: .github, name: "a/b")
        let json = #"[{"number":4,"title":"Fix","html_url":"https://github.com/a/b/pull/4","user":{"login":"Ann"},"draft":true,"requested_reviewers":[{"login":"bob"}]},{"number":5,"title":"Evil","html_url":"https://evil.example/x"}]"#
        let items = CodeHosting.parseGitHub(data(json), source: source)
        XCTAssertEqual(items?.count, 1)
        XCTAssertEqual(items?.first?.reference, "#4"); XCTAssertEqual(items?.first?.reviewers, ["bob"]); XCTAssertEqual(items?.first?.draft, true)
    }
    func testGitLabChecksTheHostAndReads() {
        let source = CodeSource(host: .gitlab, name: "g/p", baseURL: "git.example.com")
        let json = #"[{"iid":7,"title":"MR","web_url":"https://git.example.com/g/p/-/merge_requests/7","author":{"username":"zed"},"reviewers":[{"username":"amy"}],"draft":false},{"iid":8,"title":"x","web_url":"https://other.example.com/y"}]"#
        let items = CodeHosting.parseGitLab(data(json), source: source)
        XCTAssertEqual(items?.map(\.reference), ["!7"]); XCTAssertEqual(items?.first?.author, "zed")
    }
    func testBitbucket() {
        let source = CodeSource(host: .bitbucket, name: "w/r")
        let json = #"{"values":[{"id":3,"title":"PR","links":{"html":{"href":"https://bitbucket.org/w/r/pull-requests/3"}},"author":{"nickname":"kim"},"reviewers":[{"nickname":"lee"}]}]}"#
        XCTAssertEqual(CodeHosting.parseBitbucket(data(json), source: source)?.first?.reviewers, ["lee"])
    }
    func testJiraBuildsBrowseLinksAndRejectsOddKeys() {
        let source = CodeSource(host: .jira, name: "", baseURL: "team.atlassian.net")
        let json = #"{"issues":[{"key":"APP-12","fields":{"summary":"Bug","status":{"name":"In Progress"},"assignee":{"displayName":"Me"}}},{"key":"../x","fields":{"summary":"bad"}}]}"#
        let items = CodeHosting.parseJira(data(json), source: source)
        XCTAssertEqual(items?.count, 1)
        XCTAssertEqual(items?.first?.url.absoluteString, "https://team.atlassian.net/browse/APP-12")
        XCTAssertEqual(items?.first?.status, "In Progress")
    }
    func testBadJSONReturnsNil() { XCTAssertNil(CodeHosting.parse(data("{}"), source: CodeSource(host: .github, name: "a/b"))) }
    func testRequestURLs() {
        XCTAssertEqual(CodeHosting.listURL(for: CodeSource(host: .gitlab, name: "grp/sub/proj"))?.absoluteString,
                       "https://gitlab.com/api/v4/projects/grp%2Fsub%2Fproj/merge_requests?state=opened&per_page=50")
        XCTAssertNil(CodeHosting.listURL(for: CodeSource(host: .jira, name: "")))
        let jira = CodeHosting.listURL(for: CodeSource(host: .jira, name: "app", baseURL: "https://t.atlassian.net"))?.absoluteString ?? ""
        XCTAssertTrue(jira.contains("project%20=%20APP") || jira.contains("project%20%3D%20APP") || jira.contains("project = APP"))
    }
    func testBaseURLRejectsInsecureOrCredentialAddresses() {
        XCTAssertNil(CodeHosting.baseURL("http://x.example.com", default: nil))
        XCTAssertNil(CodeHosting.baseURL("https://user:pw@x.example.com", default: nil))
        XCTAssertEqual(CodeHosting.baseURL("https://x.example.com/some/path?q=1", default: nil)?.absoluteString, "https://x.example.com")
        XCTAssertEqual(CodeHosting.baseURL("", default: "https://gitlab.com")?.host, "gitlab.com")
    }
    func testValidity() {
        XCTAssertTrue(CodeSource(host: .github, name: "a/b").isValid)
        XCTAssertFalse(CodeSource(host: .github, name: "a/b/c").isValid)
        XCTAssertTrue(CodeSource(host: .gitlab, name: "a/b/c").isValid)
        XCTAssertFalse(CodeSource(host: .jira, name: "APP").isValid)   // needs an address
        XCTAssertTrue(CodeSource(host: .jira, name: "APP", baseURL: "t.atlassian.net").isValid)
    }
    func testAuthHeaders() {
        XCTAssertEqual(CodeHosting.authorization(for: .github, credential: "t")["Authorization"], "Bearer t")
        XCTAssertEqual(CodeHosting.authorization(for: .gitlab, credential: "t")["PRIVATE-TOKEN"], "t")
        XCTAssertEqual(CodeHosting.authorization(for: .jira, credential: "a:b")["Authorization"], "Basic YTpi")
        XCTAssertTrue(CodeHosting.authorization(for: .github, credential: "").isEmpty)
    }
    func testFilterByReviewerAndAuthorPerAccount() {
        let url = URL(string: "https://github.com/a/b/pull/1")!
        let items = [CodeItem(id: "1", reference: "#1", title: "a", author: "Me", url: url, reviewers: ["Bob"], source: "s", account: "github"),
                     CodeItem(id: "2", reference: "#2", title: "b", author: "ann", url: url, reviewers: ["me"], source: "s", account: "github"),
                     CodeItem(id: "3", reference: "!3", title: "c", author: "zed", url: url, reviewers: ["bob"], source: "s", account: "gitlab")]
        let users = ["github": "me", "gitlab": "Bob"]
        XCTAssertEqual(CodeHosting.filter(items, .mine, users: users).map(\.id), ["1"])
        XCTAssertEqual(CodeHosting.filter(items, .review, users: users).map(\.id), ["2", "3"])   // each against its own account's user
        XCTAssertEqual(CodeHosting.filter(items, .review, users: ["github": "me"]).map(\.id), ["2"])   // no user for gitlab: left out
        XCTAssertEqual(CodeHosting.filter(items, .all, users: [:]).count, 3)
    }
    func testCredentialsAreScopedToTheServer() {
        XCTAssertEqual(CodeSource(host: .gitlab, name: "a/b").credentialAccount, "gitlab")
        XCTAssertEqual(CodeSource(host: .gitlab, name: "a/b", baseURL: "https://gitlab.com").credentialAccount, "gitlab")
        XCTAssertEqual(CodeSource(host: .gitlab, name: "a/b", baseURL: "git.corp.example").credentialAccount, "gitlab@git.corp.example")
        XCTAssertEqual(CodeSource(host: .jira, name: "", baseURL: "team.atlassian.net").credentialAccount, "jira@team.atlassian.net")
        XCTAssertNotEqual(CodeSource(host: .jira, name: "", baseURL: "a.atlassian.net").credentialAccount, CodeSource(host: .jira, name: "", baseURL: "b.atlassian.net").credentialAccount)
        XCTAssertEqual(CodeSource(host: .github, name: "a/b").credentialAccount, "github")
    }
    func testLegacyRepositoryBecomesASource() {
        var prefs = Preferences(); prefs.repository = "x/y"
        XCTAssertEqual(prefs.effectiveCodeSources.first?.name, "x/y")
        prefs.codeSources = []
        XCTAssertTrue(prefs.effectiveCodeSources.isEmpty)
    }
}
