import CoreAudio
import NotchCore

/// Reports when this Mac starts and stops sending audio to each Bluetooth output. Event-driven: CoreAudio calls
/// back when the device list changes and when an output starts or stops running. Needs no permission.
@MainActor final class AudioPlaybackWatch {
    /// Normalized Bluetooth address, whether it is playing, and whether that was already so when watching began.
    private let changed: (String, Bool, Bool) -> Void
    private var outputs: [AudioObjectID: (address: String, listener: AudioObjectPropertyListenerBlock)] = [:]

    init(changed: @escaping (String, Bool, Bool) -> Void) { self.changed = changed }

    func start() {
        var list = Self.address(kAudioHardwarePropertyDevices)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &list, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.scan(initial: false) }
        }
        scan(initial: true)
    }
    private func scan(initial: Bool) {
        let found = Self.bluetoothOutputs()
        for (id, output) in outputs where found[id] != output.address {
            var running = Self.address(kAudioDevicePropertyDeviceIsRunningSomewhere)
            AudioObjectRemovePropertyListenerBlock(id, &running, .main, output.listener)
            outputs[id] = nil
            changed(output.address, false, false)
        }
        for (id, address) in found where outputs[id] == nil {
            let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                MainActor.assumeIsolated { self?.report(id, initial: false) }
            }
            var running = Self.address(kAudioDevicePropertyDeviceIsRunningSomewhere)
            guard AudioObjectAddPropertyListenerBlock(id, &running, .main, listener) == noErr else { continue }
            outputs[id] = (address, listener)
            report(id, initial: initial)
        }
    }
    private func report(_ id: AudioObjectID, initial: Bool) {
        guard let address = outputs[id]?.address else { return }
        var running: UInt32 = 0
        guard Self.read(id, kAudioDevicePropertyDeviceIsRunningSomewhere, &running) else { return }
        changed(address, running != 0, initial)
    }
    /// Bluetooth audio devices that have output streams, by CoreAudio ID.
    private static func bluetoothOutputs() -> [AudioObjectID: String] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr, size > 0 else { return [:] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &ids) == noErr else { return [:] }
        var result: [AudioObjectID: String] = [:]
        for id in ids {
            var transport: UInt32 = 0
            guard read(id, kAudioDevicePropertyTransportType, &transport),
                  transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE else { continue }
            var streams = address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput)
            var streamsSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &streamsSize) == noErr, streamsSize > 0 else { continue }
            var uid: Unmanaged<CFString>?
            guard read(id, kAudioDevicePropertyDeviceUID, &uid), let uid = uid?.takeRetainedValue() as String? else { continue }
            // The UID of a Bluetooth output is its address plus a suffix: "90-5F-7A-C4-82-49:output".
            result[id] = DeviceBattery.normalize(address: String(uid.prefix { $0 != ":" }))
        }
        return result
    }
    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static func read<T>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ value: inout T) -> Bool {
        var property = address(selector)
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(id, &property, 0, nil, &size, $0) } == noErr
    }
}
