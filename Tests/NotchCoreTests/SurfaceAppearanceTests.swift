import XCTest
@testable import NotchCore

final class SurfaceAppearanceTests: XCTestCase {
    func testDefaultsAreTheOriginalOpaqueSurface() {
        let look = SurfaceAppearance(Preferences())
        XCTAssertEqual(look.blackStops.map(\.opacity), [1, 1, 1], "opaque all the way down")
        XCTAssertEqual(look.tintStops.map(\.opacity), [0, 0, 0.10])
        XCTAssertEqual(look.tintStops[1].location, 0.92, accuracy: 1e-9, "glow over the last 8%")
    }
    func testClearBottomThinsTheBlackAndReachMovesTheFade() {
        var prefs = Preferences(); prefs.surfaceClear = 0.8; prefs.surfaceReach = 0.5
        let look = SurfaceAppearance(prefs)
        XCTAssertEqual(look.blackStops.map(\.opacity), [1, 1, 0.2000000000000001], accuracy: 1e-9)
        XCTAssertEqual(look.blackStops[1].location, 0.5)
    }
    func testGlassScalesBlackByDepth() {
        var prefs = Preferences(); prefs.surfaceGlass = true; prefs.glassDepth = 0.5; prefs.surfaceClear = 0.5
        XCTAssertEqual(SurfaceAppearance(prefs).blackStops.map(\.opacity), [0.5, 0.5, 0.25])
    }
    func testValuesAreClamped() {
        var prefs = Preferences(); prefs.surfaceTint = 5; prefs.surfaceReach = -1; prefs.surfaceClear = .nan; prefs.glassDepth = 0
        let look = SurfaceAppearance(prefs)
        XCTAssertEqual(look.tint, 0.3); XCTAssertEqual(look.reach, 0.05)
        XCTAssertEqual(look.clear, 0); XCTAssertEqual(look.depth, 0.3)
    }
}

private func XCTAssertEqual(_ a: [Double], _ b: [Double], accuracy: Double, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(a.count, b.count, file: file, line: line)
    for (x, y) in zip(a, b) { XCTAssertEqual(x, y, accuracy: accuracy, file: file, line: line) }
}
