import XCTest
@testable import NotchCore

final class HourlyForecastTests: XCTestCase {
    let json: [String: Any] = [
        "utc_offset_seconds": -14400,
        "hourly": [
            "time": ["2026-09-28T13:00", "2026-09-28T14:00", "2026-09-28T15:00", "2026-09-28T16:00"],
            "temperature_2m": [14.9, 15.4, 15.8, 16.1],
            "weather_code": [2, 3, 61, 3],
            "is_day": [1, 1, 1, 0],
            "precipitation_probability": [0, 5, 70, NSNull()],
        ],
    ]
    // 14:30 in New York (UTC-4) is 18:30 UTC.
    let now = ISO8601DateFormatter().date(from: "2026-09-28T18:30:00Z")!

    func testStartsAtTheCurrentHourInTheLocationsTime() {
        let hours = ForecastHour.parse(json, now: now)
        XCTAssertEqual(hours.map(\.label), ["Now", "3 PM", "4 PM"], "the hour that already ended is skipped")
        XCTAssertEqual(hours[1].precipitation, 70)
        XCTAssertNil(hours[2].precipitation, "null probability is nil, not zero")
        XCTAssertFalse(hours[2].isDay)
        XCTAssertEqual(ForecastHour.parse(json, now: now, use24Hour: true).map(\.label), ["Now", "15:00", "16:00"])
    }

    func testMissingOrShortArraysAreSafe() {
        XCTAssertTrue(ForecastHour.parse([:], now: now).isEmpty)
        let short: [String: Any] = ["hourly": ["time": ["2026-09-28T18:00", "2026-09-28T19:00"], "temperature_2m": [10.0], "weather_code": [1]]]
        XCTAssertEqual(ForecastHour.parse(short, now: now).count, 1)
    }
}
