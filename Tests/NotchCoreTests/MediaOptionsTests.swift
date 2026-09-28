import XCTest
@testable import NotchCore

final class MediaOptionsTests: XCTestCase {
    func testHiddenAppsAndPausedExpiry() {
        let filter = MediaFilter(hiddenApps: ["com.google.Chrome"], hideWhenPaused: true)
        XCTAssertTrue(filter.hides(bundleID: "com.google.Chrome"))
        XCTAssertFalse(filter.hides(bundleID: "com.apple.Music"))
        XCTAssertFalse(filter.hides(bundleID: nil))
        let start = Date(timeIntervalSince1970: 1000)
        XCTAssertFalse(filter.expires(pausedSince: start, now: start.addingTimeInterval(30)))
        XCTAssertTrue(filter.expires(pausedSince: start, now: start.addingTimeInterval(60)))
        XCTAssertFalse(filter.expires(pausedSince: nil, now: start))
        XCTAssertFalse(MediaFilter(hideWhenPaused: false).expires(pausedSince: start, now: start.addingTimeInterval(999)))
    }
    func testSeenAppsAreNewestFirstAndCapped() {
        var seen: [String] = []
        for index in 0..<15 { seen = MediaFilter.remember("app\(index)", in: seen) }
        XCTAssertEqual(seen.count, MediaFilter.seenLimit)
        XCTAssertEqual(seen.first, "app14")
        XCTAssertEqual(MediaFilter.remember("app10", in: seen).first, "app10")
        XCTAssertEqual(MediaFilter.remember("app10", in: seen).filter { $0 == "app10" }.count, 1)
        XCTAssertEqual(MediaFilter.listedApps(hidden: ["b"], seen: ["a", "b"]), ["b", "a"])
    }
    func testArtworkParsesAppleScriptRawData() {
        XCTAssertEqual(MediaArtworkParser.data(fromAppleScript: "«data rdat504E4744415441»"), Data("PNGDATA".utf8))
        XCTAssertNil(MediaArtworkParser.data(fromAppleScript: "missing value"))
        XCTAssertNil(MediaArtworkParser.data(fromAppleScript: "«data rdat50F»"), "odd length is rejected")
    }
}
