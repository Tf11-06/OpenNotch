import Foundation

/// Screen Time samples collected between saves. Recording into the saved state every 5 s re-rendered the
/// notch and rewrote state.json each time; the ledger holds the samples and merges them in one change.
public struct UsageLedger {
    private struct Pending { var name: String; var seconds: Double; var switches: Int; var firstSwitched: Bool }
    private var pending: [String: Pending] = [:]
    /// Bundle IDs in the order they were first seen, so new apps are appended in a stable order.
    private var order: [String] = []
    public init() {}

    public var isEmpty: Bool { pending.isEmpty }

    /// Adds `elapsed` seconds for an app; `switched` counts one switch into it.
    public mutating func record(bundleID: String, name: String, elapsed: Double, switched: Bool) {
        if pending[bundleID] == nil { order.append(bundleID) }
        var entry = pending[bundleID] ?? Pending(name: name, seconds: 0, switches: 0, firstSwitched: switched)
        entry.seconds += elapsed
        if switched { entry.switches += 1 }
        pending[bundleID] = entry
    }

    /// Adds the pending samples to `usage` (exactly as recording them one by one would) and empties the ledger.
    public mutating func merge(into usage: inout [UsageEntry]) {
        for id in order {
            guard let entry = pending[id] else { continue }
            if let index = usage.firstIndex(where: { $0.bundleID == id }) {
                usage[index].seconds += entry.seconds
                usage[index].switches += entry.switches
            } else {
                // An app seen for the first time starts at one switch, even when its first sample wasn't a switch.
                usage.append(UsageEntry(bundleID: id, name: entry.name, seconds: entry.seconds, switches: entry.switches + (entry.firstSwitched ? 0 : 1)))
            }
        }
        discard()
    }

    public mutating func discard() { pending = [:]; order = [] }
}
