import XCTest
@testable import NotchCore

final class DynamicNotchTests: XCTestCase {
    func testWingsFitContent() {
        XCTAssertLessThan(CollapsedActivity.wing(for: .media), CollapsedActivity.wing(for: .timer))
        XCTAssertLessThan(CollapsedActivity.wing(for: .timer), CollapsedActivity.wing(for: .approval))
        XCTAssertEqual(CollapsedActivity.maxWing, CollapsedActivity.wing(for: .device))
    }
    func testPeeksFollowTheirActivity() {
        XCTAssertEqual(PeekKind.charging.activity, .battery)
        XCTAssertEqual(PeekKind.agentDone.activity, .approval)
        for kind in PeekKind.allCases { XCTAssert((2...6).contains(kind.duration), "\(kind)") }
    }
    func testPeekIsWiderThanAnyCompactWing() {
        XCTAssertGreaterThan(PeekLayout.wing, CollapsedActivity.maxWing)
    }
}
