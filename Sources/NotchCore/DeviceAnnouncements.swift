import Foundation

/// Decides which Bluetooth connect and disconnect callbacks deserve a peek. IOBluetooth can report the same
/// device many times (a device that keeps dropping and reconnecting, or a duplicate callback), and a peek
/// every few seconds is noise: a device is announced when it connects, then stays quiet until it has been
/// gone for a while, and a disconnect is announced only for a connect that was announced.
public struct DeviceAnnouncements {
    /// How long a device must be quiet (no connect or disconnect) before its next connect is announced again.
    public static let quietPeriod: TimeInterval = 60
    private var connected = Set<String>()
    private var announced = Set<String>()
    private var lastSeen: [String: Date] = [:]
    public init() {}

    /// Devices already connected when watching starts; never announced.
    public mutating func seed(_ addresses: [String], at date: Date = Date()) {
        for address in addresses { connected.insert(address); lastSeen[address] = date }
    }
    /// True when this connect should show a peek.
    public mutating func connect(_ address: String, at date: Date = Date()) -> Bool {
        defer { lastSeen[address] = date }
        guard connected.insert(address).inserted else { return false }               // already connected: a duplicate callback
        if let last = lastSeen[address], date.timeIntervalSince(last) < Self.quietPeriod { return false }   // reconnect blip
        announced.insert(address)
        return true
    }
    /// True when this disconnect should show a peek (only after an announced connect).
    public mutating func disconnect(_ address: String, at date: Date = Date()) -> Bool {
        defer { lastSeen[address] = date }
        connected.remove(address)
        return announced.remove(address) != nil
    }
}
