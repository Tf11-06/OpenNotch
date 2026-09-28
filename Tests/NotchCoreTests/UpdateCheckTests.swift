import XCTest
@testable import NotchCore

final class UpdateCheckTests: XCTestCase {
    func testVersionsCompareNumerically() {
        XCTAssertTrue(AppVersion("0.5.10")! > AppVersion("0.5.9")!, "10 is more than 9, not less as text")
        XCTAssertTrue(AppVersion("v1.0")! > AppVersion("0.9.9")!)
        XCTAssertEqual(AppVersion("1.0")!, AppVersion("1.0.0")!, accuracy: ())
        XCTAssertEqual(AppVersion("0.6.0-beta.1")?.description, "0.6.0")
        XCTAssertNil(AppVersion("latest")); XCTAssertNil(AppVersion(""))
    }
    private func release(_ tag: String, draft: Bool = false, pre: Bool = false, url: String = "https://github.com/Tf11-06/OpenNotch/releases/tag/x") -> [String: Any] {
        ["tag_name": tag, "name": "", "draft": draft, "prerelease": pre, "html_url": url]
    }
    func testOutcomes() {
        XCTAssertEqual(UpdateCheck.outcome(json: release("v0.6.0"), statusCode: 200, current: "0.5.3"),
                       .available(UpdateCheck.Release(version: AppVersion("0.6.0")!, name: "OpenNotch 0.6.0", url: URL(string: "https://github.com/Tf11-06/OpenNotch/releases/tag/x")!)))
        XCTAssertEqual(UpdateCheck.outcome(json: release("v0.5.3"), statusCode: 200, current: "0.5.3"), .upToDate("0.5.3"))
        XCTAssertEqual(UpdateCheck.outcome(json: nil, statusCode: 404, current: "0.5.3"), .noRelease)
        XCTAssertEqual(UpdateCheck.outcome(json: nil, statusCode: 500, current: "0.5.3"), .failed)
        XCTAssertEqual(UpdateCheck.outcome(json: release("v0.6.0", pre: true), statusCode: 200, current: "0.5.3"), .failed, "pre-releases are not offered")
        XCTAssertEqual(UpdateCheck.outcome(json: release("v0.6.0", draft: true), statusCode: 200, current: "0.5.3"), .failed)
        XCTAssertEqual(UpdateCheck.outcome(json: release("v0.6.0", url: "https://evil.example/x"), statusCode: 200, current: "0.5.3"), .failed, "the link must stay on github.com")
    }
    func testDueOncePerDay() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(UpdateCheck.due(last: nil, now: now))
        XCTAssertFalse(UpdateCheck.due(last: now.addingTimeInterval(-3600), now: now))
        XCTAssertTrue(UpdateCheck.due(last: now.addingTimeInterval(-90_000), now: now))
        XCTAssertTrue(UpdateCheck.due(last: now.addingTimeInterval(500), now: now), "a clock set back checks again")
    }
}

private func XCTAssertEqual(_ a: AppVersion, _ b: AppVersion, accuracy: Void, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertFalse(a < b || b < a, file: file, line: line)
}
