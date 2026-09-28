import Foundation

/// One hour of the forecast strip, labeled in the forecast location's own time.
public struct ForecastHour: Identifiable, Equatable {
    public var id: String { time }
    public var time: String
    /// "Now" for the current hour, otherwise the location's hour ("3 PM" or "15:00" per the Mac's clock style).
    public var label: String
    public var temperature: Double
    public var code: Int
    public var isDay: Bool
    /// Chance of precipitation in percent, when the service reports it.
    public var precipitation: Int?
    public init(time: String, label: String, temperature: Double, code: Int, isDay: Bool, precipitation: Int?) {
        self.time = time; self.label = label; self.temperature = temperature; self.code = code; self.isDay = isDay; self.precipitation = precipitation
    }

    public static let stripLength = 8
    /// Shown only when rain is reasonably likely, so the strip isn't full of "3%".
    public static let precipitationThreshold = 20

    /// Parses Open-Meteo's `hourly` block (times are local to the location, `utc_offset_seconds` gives the
    /// offset). Hours that already ended are skipped, so a cached response still starts at the current hour.
    public static func parse(_ json: [String: Any], now: Date = Date(), use24Hour: Bool = false) -> [ForecastHour] {
        guard let hourly = json["hourly"] as? [String: Any], let times = hourly["time"] as? [String] else { return [] }
        let offset = json["utc_offset_seconds"] as? Int ?? 0
        let temperatures = hourly["temperature_2m"] as? [Double] ?? [], codes = hourly["weather_code"] as? [Int] ?? []
        let days = hourly["is_day"] as? [Int] ?? [], rain = hourly["precipitation_probability"] as? [Any] ?? []
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX"); local.dateFormat = "yyyy-MM-dd'T'HH:mm"
        local.timeZone = TimeZone(secondsFromGMT: offset)
        let label = DateFormatter()
        label.locale = Locale(identifier: "en_US_POSIX"); label.timeZone = local.timeZone
        label.dateFormat = use24Hour ? "HH:mm" : "h a"
        var result: [ForecastHour] = []
        for index in times.indices where index < temperatures.count && index < codes.count && temperatures[index].isFinite {
            guard let start = local.date(from: times[index]), start.addingTimeInterval(3600) > now else { continue }
            let first = result.isEmpty && start <= now
            result.append(ForecastHour(time: times[index], label: first ? "Now" : label.string(from: start),
                                       temperature: temperatures[index], code: codes[index],
                                       isDay: index < days.count ? days[index] != 0 : true,
                                       precipitation: index < rain.count ? (rain[index] as? NSNumber)?.intValue : nil))
            if result.count == stripLength { break }
        }
        return result
    }
}
