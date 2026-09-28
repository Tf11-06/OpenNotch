import XCTest
@testable import NotchCore

final class DeviceBatteryTests: XCTestCase {
    // Shape of `system_profiler SPBluetoothDataType -json` on macOS 27 (with a stray warning line first).
    let sample = """
    2026-09-28 warning: something on stderr
    {"SPBluetoothDataType": [{
      "device_connected": [
        {"Buds": {"device_address": "90:5F:7A:C4:82:49", "device_batteryLevelLeft": "100%", "device_batteryLevelRight": "90%", "device_batteryLevelCase": "74%"}},
        {"Keyboard": {"device_address": "AA:BB:CC:DD:EE:FF", "device_batteryLevelMain": "55%"}},
        {"Speaker": {"device_address": "11:22:33:44:55:66"}}
      ],
      "device_not_connected": [
        {"Old": {"device_address": "22:22:22:22:22:22", "device_batteryLevelMain": "10%"}}
      ]
    }]}
    """

    func testParsesConnectedDevicesOnly() {
        let batteries = DeviceBattery.parseSystemProfiler(sample)
        XCTAssertEqual(batteries.count, 2, "no-battery and disconnected devices are skipped")
        XCTAssertEqual(batteries["905f7ac48249"], DeviceBattery(left: 100, right: 90, caseLevel: 74))
        XCTAssertEqual(batteries["aabbccddeeff"]?.main, 55)
        XCTAssertEqual(DeviceBattery.normalize(address: "90-5f-7a-c4-82-49"), "905f7ac48249")
        XCTAssertTrue(DeviceBattery.parseSystemProfiler("not json").isEmpty)
    }

    func testSummaryReadsNaturally() {
        XCTAssertEqual(DeviceBattery(left: 100, right: 90, caseLevel: 74).summary, "L 100% · R 90% · Case 74%")
        XCTAssertEqual(DeviceBattery(left: 80, right: 80, caseLevel: 50).summary, "Buds 80% · Case 50%")
        XCTAssertEqual(DeviceBattery(main: 55).summary, "55%")
        XCTAssertEqual(DeviceBattery(left: 30, right: 12, caseLevel: 5).lowest, 12, "the case doesn't count toward low")
    }

    func testLowBatteryAlertsOnceUntilRecharged() {
        var watch = LowBatteryWatch()
        XCTAssertEqual(watch.update(["a": DeviceBattery(main: 50)]), [])
        XCTAssertEqual(watch.update(["a": DeviceBattery(main: 19)]), ["a"])
        XCTAssertEqual(watch.update(["a": DeviceBattery(main: 21)]), [], "hovering near the line doesn't re-alert")
        XCTAssertEqual(watch.update(["a": DeviceBattery(main: 18)]), [])
        XCTAssertEqual(watch.update(["a": DeviceBattery(main: 60)]), [])
        XCTAssertEqual(watch.update(["a": DeviceBattery(main: 15)]), ["a"], "rearmed after charging")
    }
}
