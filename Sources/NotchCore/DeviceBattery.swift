import Foundation

/// Battery levels of a Bluetooth accessory: each earbud and the case for AirPods and Beats, or one level
/// for a keyboard, mouse, trackpad or headphones.
public struct DeviceBattery: Equatable {
    public var left: Int?
    public var right: Int?
    public var caseLevel: Int?
    public var main: Int?
    public init(left: Int? = nil, right: Int? = nil, caseLevel: Int? = nil, main: Int? = nil) {
        self.left = left; self.right = right; self.caseLevel = caseLevel; self.main = main
    }
    public var isEmpty: Bool { left == nil && right == nil && caseLevel == nil && main == nil }
    public var hasBuds: Bool { left != nil || right != nil }
    /// What low-battery alerts watch: the emptier earbud, or the single level (the case charges the buds).
    public var lowest: Int? { [left, right, main].compactMap { $0 }.min() }
    /// Levels as short parts: "L 90%", "R 85%", "Case 60%", or one "82%". Equal buds read as one "Buds 90%".
    public var parts: [String] {
        var result: [String] = []
        if let left, let right, left == right { result.append("Buds \(left)%") } else {
            if let left { result.append("L \(left)%") }
            if let right { result.append("R \(right)%") }
        }
        if let main, !hasBuds { result.append("\(main)%") }
        if let caseLevel { result.append("Case \(caseLevel)%") }
        return result
    }
    public var summary: String { parts.joined(separator: " · ") }

    public static let lowLevel = 20
    /// Level must climb back above this before another low alert (so 19-20-19 doesn't alert twice).
    public static let rearmLevel = 25

    /// Bluetooth addresses as lowercase hex without separators: IOBluetooth writes `90-5f-7a-…`,
    /// system_profiler `90:5F:7A:…`, and IORegistry either.
    public static func normalize(address: String) -> String {
        address.lowercased().filter { $0.isHexDigit }
    }
    static func level(_ value: Any?) -> Int? {
        let number: Int?
        if let string = value as? String { number = Int(string.trimmingCharacters(in: CharacterSet(charactersIn: "% "))) }
        else { number = (value as? NSNumber)?.intValue }
        return number.flatMap { (0...100).contains($0) ? $0 : nil }
    }

    /// Levels by normalized address from `system_profiler SPBluetoothDataType -json`. Only devices listed as
    /// connected count: macOS keeps the last levels of disconnected devices, which would be stale.
    public static func parseSystemProfiler(_ output: String) -> [String: DeviceBattery] {
        guard let start = output.firstIndex(of: "{"),
              let root = try? JSONSerialization.jsonObject(with: Data(output[start...].utf8)) as? [String: Any],
              let controllers = root["SPBluetoothDataType"] as? [[String: Any]] else { return [:] }
        var result: [String: DeviceBattery] = [:]
        for controller in controllers {
            for entry in controller["device_connected"] as? [[String: Any]] ?? [] {
                for case let info as [String: Any] in entry.values {
                    guard let address = info["device_address"] as? String else { continue }
                    let battery = DeviceBattery(left: level(info["device_batteryLevelLeft"]), right: level(info["device_batteryLevelRight"]),
                                                caseLevel: level(info["device_batteryLevelCase"]), main: level(info["device_batteryLevelMain"]))
                    if !battery.isEmpty { result[normalize(address: address)] = battery }
                }
            }
        }
        return result
    }
}

/// Decides when a connected accessory's battery deserves a one-time low-battery peek.
public struct LowBatteryWatch {
    private var alerted = Set<String>()
    public init() {}
    /// Returns the addresses that just went low. Each alerts once until it charges past the rearm level.
    public mutating func update(_ batteries: [String: DeviceBattery]) -> [String] {
        var low: [String] = []
        for (address, battery) in batteries.sorted(by: { $0.key < $1.key }) {
            guard let level = battery.lowest else { continue }
            if level <= DeviceBattery.lowLevel {
                if alerted.insert(address).inserted { low.append(address) }
            } else if level >= DeviceBattery.rearmLevel {
                alerted.remove(address)
            }
        }
        return low
    }
}
