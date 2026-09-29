import XCTest
@testable import NotchCore

final class HUDKeysTests: XCTestCase {
    func data1(_ code: Int, state: Int, repeatFlag: Int = 0) -> Int { (code << 16) | (state << 8) | repeatFlag }
    func testDecodesKeyDownUpAndRepeat() {
        XCTAssertEqual(HUDKey.decode(data1: data1(0, state: 0xA)), .init(key: .soundUp, isDown: true, isRepeat: false))
        XCTAssertEqual(HUDKey.decode(data1: data1(3, state: 0xB)), .init(key: .brightnessDown, isDown: false, isRepeat: false))
        XCTAssertEqual(HUDKey.decode(data1: data1(7, state: 0xA, repeatFlag: 1))?.isRepeat, true)
    }
    func testIgnoresOtherKeysAndStates() {
        XCTAssertNil(HUDKey.decode(data1: data1(16, state: 0xA)))   // play/pause
        XCTAssertNil(HUDKey.decode(data1: data1(0, state: 0x5)))
    }
    func testStepsSnapToTheGrid() {
        XCTAssertEqual(HUDStep.next(0.5, up: true, fine: false), 0.5625, accuracy: 0.0001)
        XCTAssertEqual(HUDStep.next(0.5, up: false, fine: false), 0.4375, accuracy: 0.0001)
        XCTAssertEqual(HUDStep.next(0.53, up: true, fine: false), 0.5625, accuracy: 0.0001)   // off-grid goes to the next mark
        XCTAssertEqual(HUDStep.next(0.53, up: false, fine: false), 0.5, accuracy: 0.0001)
        XCTAssertEqual(HUDStep.next(0.5, up: true, fine: true), 0.515625, accuracy: 0.0001)
        XCTAssertEqual(HUDStep.next(1, up: true, fine: false), 1)
        XCTAssertEqual(HUDStep.next(0, up: false, fine: false), 0)
    }
    func testSymbols() {
        XCTAssertEqual(HUDStep.volumeSymbol(level: 0.8, muted: true), "speaker.slash.fill")
        XCTAssertEqual(HUDStep.volumeSymbol(level: 0.2, muted: false), "speaker.wave.1.fill")
        XCTAssertEqual(HUDStep.volumeSymbol(level: 0.9, muted: false), "speaker.wave.3.fill")
    }
}
