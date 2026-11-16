import XCTest
@testable import NotchCore

final class TouchLayoutTests: XCTestCase {
    func testNoAuxiliaryAreasMeansNoNotch() {
        XCTAssertEqual(Cutout.detect(auxiliaryGap: nil), .none)
        XCTAssertFalse(Cutout.detect(auxiliaryGap: nil).isPhysicalNotch)
    }
    func testNotchWidthKeepsTheOriginalMinimum() {
        XCTAssertEqual(Cutout.detect(auxiliaryGap: 200), .physicalNotch(width: 200))
        XCTAssertEqual(Cutout.detect(auxiliaryGap: 100), .physicalNotch(width: 140))
        XCTAssertEqual(Cutout.detect(auxiliaryGap: .nan), .physicalNotch(width: 140))
        XCTAssertTrue(Cutout.detect(auxiliaryGap: 200).isPhysicalNotch)
    }
    func testTouchModeOffChangesNothing() {
        XCTAssertEqual(TouchLayout.hitSize(visible: 28, touch: false), 28)
        XCTAssertEqual(TouchLayout.dockStep(touch: false), 38)
    }
    func testTouchModeGrowsSmallTargetsOnly() {
        XCTAssertEqual(TouchLayout.hitSize(visible: 28, touch: true), 36)
        XCTAssertEqual(TouchLayout.hitSize(visible: 44, touch: true), 44)
        XCTAssertEqual(TouchLayout.dockStep(touch: true), 44)
    }
}
