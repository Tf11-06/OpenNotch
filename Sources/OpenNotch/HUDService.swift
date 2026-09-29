import AppKit
import CoreAudio
import NotchCore

/// Volume and brightness in the notch instead of the macOS HUD. With "Replace the macOS HUD" on, an event tap
/// (needs Accessibility) takes the volume, mute and brightness keys, applies them itself and shows a peek.
/// Nothing runs while the keys are idle: the tap only wakes for media keys and the audio listener for changes.
@MainActor final class HUDService {
    private weak var store: Store?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var lastDevice: AudioDeviceID = 0

    init(store: Store) { self.store = store }
    var isRunning: Bool { tap != nil }
    /// Taking over the media keys needs Accessibility (to consume them) and Input Monitoring (to see them).
    /// Checked silently; only `requestAccess` shows the system prompts, and only when the user asks.
    static var permitted: Bool { AXIsProcessTrusted() && CGPreflightListenEventAccess() }
    static func requestAccess() {
        if !AXIsProcessTrusted() { _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) }
        if !CGPreflightListenEventAccess() { CGRequestListenEventAccess() }
    }

    func sync(enabled: Bool) {
        if enabled { start() } else { stop() }
    }

    private func start() {
        guard tap == nil, Self.permitted else { return }
        let mask = CGEventMask(1 << 14)   // NX_SYSDEFINED
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let service = Unmanaged<HUDService>.fromOpaque(refcon).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                DispatchQueue.main.async { service.reenable() }
                return Unmanaged.passUnretained(event)
            }
            guard type.rawValue == 14, let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8,
                  let press = HUDKey.decode(data1: ns.data1) else { return Unmanaged.passUnretained(event) }
            // Brightness keys only when this Mac exposes a brightness we can set; otherwise let macOS handle them.
            if press.key.isBrightness, Brightness.get() == nil { return Unmanaged.passUnretained(event) }
            // Likewise for outputs with no software volume (some HDMI and DisplayPort speakers): macOS shows its own notice.
            if !press.key.isBrightness, Audio.defaultOutput().flatMap(Audio.volume) == nil { return Unmanaged.passUnretained(event) }
            if press.isDown {
                let fine = event.flags.contains(.maskShift) && event.flags.contains(.maskAlternate)
                DispatchQueue.main.async { service.handle(press.key, fine: fine) }
            }
            return nil   // swallow both the press and the release
        }
        guard let created = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                              eventsOfInterest: mask, callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = created
        source = CFMachPortCreateRunLoopSource(nil, created, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: created, enable: true)
        startListening()
    }
    private func reenable() { if let tap { CGEvent.tapEnable(tap: tap, enable: true) } }
    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        tap = nil; source = nil
        stopListening()
    }

    // MARK: Keys

    private func handle(_ key: HUDKey, fine: Bool) {
        switch key {
        case .soundUp, .soundDown:
            guard let device = Audio.defaultOutput() else { return }
            var level = Audio.volume(device) ?? 0
            if Audio.muted(device) == true { Audio.setMuted(device, false); if key == .soundDown { level = 0 } }
            let next = HUDStep.next(level, up: key == .soundUp, fine: fine)
            Audio.setVolume(device, next)
            showVolume(level: next, muted: false)
        case .mute:
            guard let device = Audio.defaultOutput() else { return }
            let now = !(Audio.muted(device) ?? false)
            Audio.setMuted(device, now)
            showVolume(level: Audio.volume(device) ?? 0, muted: now)
        case .brightnessUp, .brightnessDown:
            guard let level = Brightness.get() else { return }
            let next = HUDStep.next(level, up: key == .brightnessUp, fine: fine)
            Brightness.set(next)
            store?.showHUD(symbol: next > 0.5 ? "sun.max.fill" : "sun.min.fill", title: "Brightness", level: Double(next))
        }
    }
    private func showVolume(level: Float, muted: Bool) {
        store?.showHUD(symbol: HUDStep.volumeSymbol(level: level, muted: muted), title: muted ? "Muted" : "Volume", level: muted ? 0 : Double(level))
    }

    // MARK: Volume changed elsewhere (menu bar, keyboard of another device, an app): show it too

    private typealias Listener = (object: AudioObjectID, address: AudioObjectPropertyAddress, block: AudioObjectPropertyListenerBlock)
    /// The listener for the default output device changing, and the volume and mute listeners on that device.
    private var defaultDeviceListener: Listener?
    private var deviceListeners: [Listener] = []

    private func add(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope, element: UInt32,
                     _ handler: @escaping @MainActor () -> Void) -> Listener? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
        guard AudioObjectHasProperty(object, &address) else { return nil }
        let block: AudioObjectPropertyListenerBlock = { _, _ in MainActor.assumeIsolated { handler() } }
        guard AudioObjectAddPropertyListenerBlock(object, &address, .main, block) == noErr else { return nil }
        return (object, address, block)
    }
    private func remove(_ listener: Listener) {
        var address = listener.address
        AudioObjectRemovePropertyListenerBlock(listener.object, &address, .main, listener.block)
    }
    private func startListening() {
        guard defaultDeviceListener == nil else { return }
        defaultDeviceListener = add(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal, element: kAudioObjectPropertyElementMain) { [weak self] in self?.watchDevice() }
        watchDevice()
    }
    private func stopListening() {
        deviceListeners.forEach(remove); deviceListeners = []
        if let defaultDeviceListener { remove(defaultDeviceListener) }
        defaultDeviceListener = nil; lastDevice = 0
    }
    private func watchDevice() {
        guard let device = Audio.defaultOutput(), device != lastDevice else { return }
        deviceListeners.forEach(remove); deviceListeners = []
        lastDevice = device
        for selector in [kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyMute] {
            for element: UInt32 in [kAudioObjectPropertyElementMain, 1] {
                if let listener = add(device, selector, scope: kAudioDevicePropertyScopeOutput, element: element, { [weak self] in
                    guard let self, self.tap != nil, let device = Audio.defaultOutput() else { return }
                    self.showVolume(level: Audio.volume(device) ?? 0, muted: Audio.muted(device) ?? false)
                }) { deviceListeners.append(listener) }
            }
        }
    }
}

/// CoreAudio volume for the default output device (main element, or the first channel on devices without one).
enum Audio {
    static func defaultOutput() -> AudioDeviceID? {
        var device = AudioDeviceID(0); var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr, device != 0 else { return nil }
        return device
    }
    private static func address(_ selector: AudioObjectPropertySelector, element: UInt32) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
    }
    static func volume(_ device: AudioDeviceID) -> Float? {
        for element: UInt32 in [kAudioObjectPropertyElementMain, 1] {
            var address = address(kAudioDevicePropertyVolumeScalar, element: element)
            var value = Float32(0); var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectHasProperty(device, &address), AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr { return value }
        }
        return nil
    }
    static func setVolume(_ device: AudioDeviceID, _ value: Float) {
        var value = Float32(value)
        var done = false
        var main = address(kAudioDevicePropertyVolumeScalar, element: kAudioObjectPropertyElementMain)
        if AudioObjectHasProperty(device, &main) { done = AudioObjectSetPropertyData(device, &main, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == noErr }
        if !done { for channel: UInt32 in [1, 2] { var a = address(kAudioDevicePropertyVolumeScalar, element: channel); if AudioObjectHasProperty(device, &a) { AudioObjectSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) } } }
    }
    static func muted(_ device: AudioDeviceID) -> Bool? {
        for element: UInt32 in [kAudioObjectPropertyElementMain, 1] {
            var address = address(kAudioDevicePropertyMute, element: element)
            var value = UInt32(0); var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectHasProperty(device, &address), AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr { return value != 0 }
        }
        return nil
    }
    static func setMuted(_ device: AudioDeviceID, _ on: Bool) {
        var value: UInt32 = on ? 1 : 0
        for element: UInt32 in [kAudioObjectPropertyElementMain, 1, 2] {
            var address = address(kAudioDevicePropertyMute, element: element)
            if AudioObjectHasProperty(device, &address) { AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) }
        }
    }
}

/// The built-in display's brightness through DisplayServices (a private framework, loaded only when the HUD
/// replacement is on). External displays don't answer, and then the keys are left to macOS.
enum Brightness {
    private typealias Getter = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias Setter = @convention(c) (UInt32, Float) -> Int32
    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle, let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }
    private static var display: UInt32 {
        var count: UInt32 = 0; var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        CGGetActiveDisplayList(8, &ids, &count)
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }
    static func get() -> Float? {
        guard let getter = symbol("DisplayServicesGetBrightness", as: Getter.self) else { return nil }
        var value: Float = 0
        return getter(display, &value) == 0 ? value : nil
    }
    static func set(_ value: Float) {
        _ = symbol("DisplayServicesSetBrightness", as: Setter.self)?(display, value)
    }
}
