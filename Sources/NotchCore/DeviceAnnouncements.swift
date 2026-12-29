import Foundation

/// Decides which Bluetooth connect and disconnect callbacks deserve a peek. IOBluetooth can report the same
/// device many times, and AirPods can drop and reconnect every minute or two, so a connect is announced at
/// most once per cooldown for each device, and a disconnect is announced only for a connect that was announced.
public struct DeviceAnnouncements {
    /// How long after an announced connect the same device's next connects stay silent. Counted from the
    /// announcement, not the latest flap, so a device that keeps reconnecting cannot keep extending it.
    public static let cooldown: TimeInterval = 15 * 60
    private var connected = Set<String>()
    private var announced = Set<String>()
    private var lastAnnounced: [String: Date] = [:]
    public init() {}

    /// Devices already connected when watching starts; never announced.
    public mutating func seed(_ addresses: [String]) {
        connected.formUnion(addresses)
    }
    /// True when this connect should show a peek.
    public mutating func connect(_ address: String, at date: Date = Date()) -> Bool {
        guard connected.insert(address).inserted else { return false }               // already connected: a duplicate callback
        if let last = lastAnnounced[address], date.timeIntervalSince(last) < Self.cooldown { return false }
        lastAnnounced[address] = date
        announced.insert(address)
        return true
    }
    /// True when this disconnect should show a peek (only after an announced connect).
    public mutating func disconnect(_ address: String) -> Bool {
        connected.remove(address)
        return announced.remove(address) != nil
    }
}

/// Decides when headphones or a speaker deserve a peek. A Mac links to AirPods while they are playing from a
/// phone, so a connection says nothing; only audio from this Mac does.
public struct PlaybackAnnouncements {
    /// How long this Mac's audio to a device must have been stopped before it is announced again, so pauses,
    /// skipped tracks and brief drops stay silent.
    public static let quietPeriod: TimeInterval = 15 * 60
    private var playing = Set<String>()
    private var stoppedAt: [String: Date] = [:]
    public init() {}

    /// Devices already playing when watching starts; never announced.
    public mutating func seed(_ address: String) {
        playing.insert(address)
    }
    /// True when this start of playback should show a peek.
    public mutating func started(_ address: String, at date: Date = Date()) -> Bool {
        guard playing.insert(address).inserted else { return false }
        if let stopped = stoppedAt[address], date.timeIntervalSince(stopped) < Self.quietPeriod { return false }
        return true
    }
    /// Playback ended or the device went away. Ignored unless it was playing.
    public mutating func stopped(_ address: String, at date: Date = Date()) {
        if playing.remove(address) != nil { stoppedAt[address] = date }
    }
}
