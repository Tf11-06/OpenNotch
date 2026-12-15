import AppKit
import Combine
import IOKit.ps
import IOBluetooth
import CoreBluetooth
import NotchCore
import Darwin
import ApplicationServices

@MainActor final class SystemService: ObservableObject {
    @Published var cpu = 0.0
    @Published var memory = 0.0
    @Published var storage = 0.0
    @Published var battery: Int?
    @Published var charging = false
    // Detailed metrics, sampled only while the System module is open.
    @Published var gpu: Double?
    @Published var memoryUsedBytes = 0.0
    @Published var swapUsedBytes = 0.0
    @Published var swapTotalBytes = 0.0
    @Published var networkIn = 0.0
    @Published var networkOut = 0.0
    @Published var diskRead = 0.0
    @Published var diskWrite = 0.0
    @Published var storageFreeBytes = 0.0
    @Published var batteryMinutes: Int?
    @Published var cores: [Double] = []
    /// Average and hottest die temperature in °C (nil where the sensors are unavailable).
    @Published var temperature: Double?
    @Published var hottest: Double?
    /// Set when the charger is plugged in or removed (power-source notification, no polling).
    @Published var chargingChangedAt: Date?
    private var powerSource: CFRunLoopSource?
    func startPowerWatch() {
        guard powerSource == nil else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        powerSource = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let service = Unmanaged<SystemService>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated {
                let wasCharging = service.charging
                service.refresh()
                if service.charging != wasCharging { service.chargingChangedAt = Date() }
            }
        }, context)?.takeRetainedValue()
        if let powerSource { CFRunLoopAddSource(CFRunLoopGetMain(), powerSource, .defaultMode) }
        refresh() // first battery reading; later ones come from the notification
    }
    @Published var cpuUser = 0.0
    @Published var cpuSystem = 0.0
    private var previousTicks: (UInt32, UInt32, UInt32, UInt32)?
    private var previousCoreTicks: [[UInt32]] = []
    private var previousNetwork: (inBytes: UInt64, outBytes: UInt64, at: Date)?
    private var previousDisk: (read: UInt64, write: UInt64, at: Date)?
    private func sampleTemperature() {
        let reading = Thermals.read()
        temperature = reading?.average; hottest = reading?.hottest
    }
    func refresh(detailed: Bool = false) {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        if result == KERN_SUCCESS {
            let ticks = info.cpu_ticks
            if let old = previousTicks {
                let user = Double(ticks.0 &- old.0), system = Double(ticks.1 &- old.1)
                let idle = Double(ticks.2 &- old.2), nice = Double(ticks.3 &- old.3)
                let total = user + system + idle + nice
                if total > 0 { cpu = (user + system + nice) / total; cpuUser = (user + nice) / total; cpuSystem = system / total }
            }
            previousTicks = ticks
        }
        var stats = vm_statistics64()
        var vmCount = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let vmResult = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(vmCount)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &vmCount) }
        }
        if vmResult == KERN_SUCCESS {
            let pages = Double(stats.active_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)
            memoryUsedBytes = pages * Double(vm_kernel_page_size)
            memory = min(1, memoryUsedBytes / Double(ProcessInfo.processInfo.physicalMemory))
        }
        if detailed || storageFreeBytes == 0 { sampleStorage() }
        if let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] {
            battery = nil
            for source in sources {
                if let item = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any],
                   let current = item[kIOPSCurrentCapacityKey] as? Int,
                   let maximum = item[kIOPSMaxCapacityKey] as? Int, maximum > 0 {
                    battery = Int(Double(current) / Double(maximum) * 100)
                    charging = (item[kIOPSIsChargingKey] as? Bool) ?? false
                    let minutes = (item[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int) ?? -1
                    batteryMinutes = minutes > 0 ? minutes : nil
                    break
                }
            }
        }
        if detailed { sampleDetails(); sampleTemperature() }
    }
    /// Free-space lookups go through CacheDelete and cost tens of milliseconds, so they run only when shown.
    private func sampleStorage() {
        if let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
           let total = values.volumeTotalCapacity, let available = values.volumeAvailableCapacityForImportantUsage, total > 0 {
            storage = 1 - Double(available) / Double(total)
            storageFreeBytes = Double(available)
        }
    }
    private func sampleDetails() {
        let now = Date()
        // Swap
        var swap = xsw_usage(); var size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 { swapUsedBytes = Double(swap.xsu_used); swapTotalBytes = Double(swap.xsu_total) }
        // Per-core CPU
        var processorCount: natural_t = 0; var infoArray: processor_info_array_t?; var infoCount: mach_msg_type_number_t = 0
        if host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &processorCount, &infoArray, &infoCount) == KERN_SUCCESS, let infoArray {
            var ticks: [[UInt32]] = []
            for core in 0..<Int(processorCount) {
                let base = core * Int(CPU_STATE_MAX)
                ticks.append((0..<Int(CPU_STATE_MAX)).map { UInt32(bitPattern: infoArray[base + $0]) })
            }
            if previousCoreTicks.count == ticks.count {
                cores = zip(ticks, previousCoreTicks).map { new, old in
                    let busy = Double((new[Int(CPU_STATE_USER)] &- old[Int(CPU_STATE_USER)]) &+ (new[Int(CPU_STATE_SYSTEM)] &- old[Int(CPU_STATE_SYSTEM)]) &+ (new[Int(CPU_STATE_NICE)] &- old[Int(CPU_STATE_NICE)]))
                    let total = busy + Double(new[Int(CPU_STATE_IDLE)] &- old[Int(CPU_STATE_IDLE)])
                    return total > 0 ? busy / total : 0
                }
            }
            else if cores.count != ticks.count { cores = Array(repeating: 0, count: ticks.count) }
            previousCoreTicks = ticks
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: infoArray), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        // Network throughput across non-loopback interfaces
        var addresses: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&addresses) == 0, let first = addresses {
            var inBytes: UInt64 = 0, outBytes: UInt64 = 0
            var cursor: UnsafeMutablePointer<ifaddrs>? = first
            while let entry = cursor {
                if let address = entry.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK),
                   (entry.pointee.ifa_flags & UInt32(IFF_LOOPBACK)) == 0, let data = entry.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                    inBytes += UInt64(data.pointee.ifi_ibytes); outBytes += UInt64(data.pointee.ifi_obytes)
                }
                cursor = entry.pointee.ifa_next
            }
            freeifaddrs(first)
            if let old = previousNetwork, inBytes >= old.inBytes, outBytes >= old.outBytes {
                let seconds = max(0.5, now.timeIntervalSince(old.at))
                networkIn = Double(inBytes - old.inBytes) / seconds; networkOut = Double(outBytes - old.outBytes) / seconds
            }
            previousNetwork = (inBytes, outBytes, now)
        }
        // Disk I/O and GPU utilization from the IORegistry
        var read: UInt64 = 0, write: UInt64 = 0
        forEachService("IOBlockStorageDriver") { service in
            if let stats = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any] {
                read += (stats["Bytes (Read)"] as? UInt64) ?? 0; write += (stats["Bytes (Write)"] as? UInt64) ?? 0
            }
        }
        if let old = previousDisk, read >= old.read, write >= old.write {
            let seconds = max(0.5, now.timeIntervalSince(old.at))
            diskRead = Double(read - old.read) / seconds; diskWrite = Double(write - old.write) / seconds
        }
        previousDisk = (read, write, now)
        var utilization: Double?
        forEachService("IOAccelerator") { service in
            if let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any],
               let value = stats["Device Utilization %"] as? Int { utilization = max(utilization ?? 0, Double(value) / 100) }
        }
        gpu = utilization
    }
    private func forEachService(_ className: String, _ body: (io_object_t) -> Void) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iterator) }
        var service = IOIteratorNext(iterator)
        while service != 0 { body(service); IOObjectRelease(service); service = IOIteratorNext(iterator) }
    }
}

struct ConnectedDevice: Identifiable {
    var id: String
    var name: String
    var connected: Bool
    var address: String { DeviceBattery.normalize(address: id) }
}
@MainActor final class BluetoothService: NSObject, ObservableObject {
    @Published var devices: [ConnectedDevice] = []
    @Published var refreshed = false
    /// Most recent connect or disconnect, shown briefly in the collapsed notch.
    @Published var lastEvent: (name: String, connected: Bool, at: Date, address: String)?
    /// Levels of connected accessories by normalized address (AirPods buds and case, keyboards, mice…).
    @Published private(set) var batteries: [String: DeviceBattery] = [:]
    /// A connected accessory just ran low; shown once as a peek.
    @Published var lowBattery: (name: String, battery: DeviceBattery, at: Date)?
    private var connectNotification: IOBluetoothUserNotification?
    private var watching = false
    private var lowWatch = LowBatteryWatch()
    private var batteryTimer: Timer?
    private var readingBatteries = false
    private var authorized: Bool { CBManager.authorization == .allowedAlways }
    /// Event-driven: IOBluetooth calls back on connect, and each device gets a disconnect callback.
    func startWatching() {
        // Never trigger the Bluetooth permission prompt from here; the Bluetooth module asks when opened.
        guard !watching, authorized else { return }
        watching = true
        connectNotification = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(deviceConnected(_:device:)))
        refreshBatteries()
        playbackWatch.start()
    }
    /// Headphones and speakers are announced when this Mac plays to them, not when they connect.
    private func playbackChanged(_ address: String, playing: Bool, initial: Bool) {
        guard playing else { return playback.stopped(address) }
        guard !initial else { return playback.seed(address) }
        guard playback.started(address) else { return }
        lastEvent = (name(for: address), true, Date(), address)
        refreshBatteries(after: 1.5)
        refreshBatteries(after: 5)
    }
    @objc private func deviceConnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let address = DeviceBattery.normalize(address: device.addressString ?? "")
        // One disconnect observer per device; a reconnect must not stack another one.
        if watchedDisconnects.insert(address).inserted {
            device.register(forDisconnectNotification: self, selector: #selector(deviceDisconnected(_:device:)))
        }
        // The connect callback fires once for every already-connected device at registration; ignore those.
        guard Date().timeIntervalSince(startedAt) > 3 else { announcements.seed([address]); return }
        // AirPods report their levels a moment after connecting. Read them even when the connect stays silent:
        // the disconnect cleared them.
        refreshBatteries(after: 1.5)
        refreshBatteries(after: 5)
        // A Mac links to headphones that are playing from a phone, so audio devices wait for playback.
        guard device.deviceClassMajor != BluetoothDeviceClassMajor(kBluetoothDeviceClassMajorAudio) else { return }
        // Repeated or bouncing connections of the same device are not new news.
        guard announcements.connect(address) else { return }
        lastEvent = (device.name ?? "Bluetooth device", true, Date(), address)
    }
    @objc private func deviceDisconnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        notification.unregister()
        let address = DeviceBattery.normalize(address: device.addressString ?? "")
        watchedDisconnects.remove(address)
        if announcements.disconnect(address) { lastEvent = (device.name ?? "Bluetooth device", false, Date(), address) }
        batteries[address] = nil
        refreshBatteries(after: 2)
    }
    private let startedAt = Date()
    private var announcements = DeviceAnnouncements()
    private var playback = PlaybackAnnouncements()
    private lazy var playbackWatch = AudioPlaybackWatch { [weak self] address, playing, initial in
        self?.playbackChanged(address, playing: playing, initial: initial)
    }
    private var watchedDisconnects = Set<String>()
    func refresh() {
        defer { startWatching() }
        devices = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).map {
            ConnectedDevice(id: $0.addressString ?? UUID().uuidString, name: $0.name ?? "Bluetooth device", connected: $0.isConnected())
        }.sorted { $0.connected && !$1.connected }
        refreshed = true
        refreshBatteries()
    }
    func battery(for device: ConnectedDevice) -> DeviceBattery? { device.connected ? batteries[device.address] : nil }
    func battery(address: String) -> DeviceBattery? { batteries[address] }
    /// Fixture data for the capture gallery.
    func loadPreview(_ batteries: [String: DeviceBattery]) { self.batteries = batteries }

    private func refreshBatteries(after delay: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.refreshBatteries() }
    }
    /// Reads levels on demand (connect, the Bluetooth module, then every 10 minutes while an accessory with a
    /// battery stays connected). Nothing runs while none is connected. About 0.04 s of CPU per read.
    func refreshBatteries() {
        guard authorized, !readingBatteries else { return }
        readingBatteries = true
        Task {
            let output = (try? await Command.run("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json", "-detailLevel", "basic"], timeout: 15)) ?? ""
            var result = DeviceBattery.parseSystemProfiler(output)
            // Magic Keyboard, Mouse and Trackpad publish their level in the IORegistry.
            for (address, level) in Self.accessoryLevels() where result[address] == nil { result[address] = DeviceBattery(main: level) }
            readingBatteries = false
            if result != batteries { batteries = result }
            for address in lowWatch.update(result) {
                if let battery = result[address] { lowBattery = (name(for: address), battery, Date()) }
            }
            if result.isEmpty { batteryTimer?.invalidate(); batteryTimer = nil }
            else if batteryTimer == nil {
                let timer = Timer(timeInterval: 600, repeats: true) { [weak self] _ in Task { @MainActor in self?.refreshBatteries() } }
                timer.tolerance = 60
                RunLoop.main.add(timer, forMode: .common)
                batteryTimer = timer
            }
        }
    }
    func name(for address: String) -> String {
        if let device = devices.first(where: { $0.address == address }) { return device.name }
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
        return paired.first { DeviceBattery.normalize(address: $0.addressString ?? "") == address }?.name ?? "Bluetooth device"
    }
    private static func accessoryLevels() -> [String: Int] {
        var result: [String: Int] = [:]
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDeviceManagementHIDEventService"), &iterator) == KERN_SUCCESS else { return result }
        defer { IOObjectRelease(iterator) }
        var service = IOIteratorNext(iterator)
        while service != 0 {
            let property = { (key: String) in IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
            if let level = property("BatteryPercent") as? Int, (0...100).contains(level), let address = property("DeviceAddress") as? String {
                result[DeviceBattery.normalize(address: address)] = level
            }
            IOObjectRelease(service); service = IOIteratorNext(iterator)
        }
        return result
    }
}

/// One place a window can be snapped: a built-in layout or one the user drew (a fraction of the usable screen).
struct SnapZone: Identifiable, Hashable {
    var id: String
    var title: String
    var normalized: CGRect
    init(_ layout: SnapLayout) { id = layout.rawValue; title = layout.title; normalized = layout.normalized }
    init(_ custom: CustomSnapZone) { id = custom.zoneID; title = custom.displayName; normalized = custom.rect }
}
enum SnapLayout: String, CaseIterable, Identifiable {
    case left, right, thirdLeft, thirdCenter, thirdRight, topLeft, topRight, bottomLeft, bottomRight, maximize
    var id: String { rawValue }
    var title: String { loc(englishTitle) }
    var englishTitle: String {
        switch self {
        case .left: return "Left half"
        case .right: return "Right half"
        case .thirdLeft: return "Left third"
        case .thirdCenter: return "Center third"
        case .thirdRight: return "Right third"
        case .topLeft: return "Top left"
        case .topRight: return "Top right"
        case .bottomLeft: return "Bottom left"
        case .bottomRight: return "Bottom right"
        case .maximize: return "Maximize"
        }
    }
    var normalized: CGRect {
        switch self {
        case .left: return CGRect(x: 0, y: 0, width: 0.5, height: 1)
        case .right: return CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        case .thirdLeft: return CGRect(x: 0, y: 0, width: 1.0/3, height: 1)
        case .thirdCenter: return CGRect(x: 1.0/3, y: 0, width: 1.0/3, height: 1)
        case .thirdRight: return CGRect(x: 2.0/3, y: 0, width: 1.0/3, height: 1)
        case .topLeft: return CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .topRight: return CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .bottomLeft: return CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .bottomRight: return CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .maximize: return CGRect(x: 0, y: 0, width: 1, height: 1)
        }
    }
}
@MainActor final class SnapService: ObservableObject {
    @Published private(set) var canUndo = false
    private struct UndoPlacement { let window: AXUIElement; let pid: pid_t; let origin: CGPoint; let size: CGSize }
    private var undoPlacement: UndoPlacement?
    private var targetPID: pid_t?
    func rememberFrontmostApp() {
        if let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            targetPID = app.processIdentifier
        }
    }
    static let defaultZones: [SnapLayout] = [.left, .thirdLeft, .thirdCenter, .thirdRight, .right, .maximize]
    /// The frontmost other app's focused window, in AppKit screen coordinates (nil without Accessibility).
    func frontmostWindowFrame() -> (pid: pid_t, frame: CGRect)? {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        var rawWindow: CFTypeRef?
        let element = AXUIElementCreateApplication(app.processIdentifier)
        // A hung app must not freeze the notch: give up after a quarter second instead of AX's ~6 s default.
        AXUIElementSetMessagingTimeout(element, 0.25)
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &rawWindow) == .success,
              let rawWindow, CFGetTypeID(rawWindow) == AXUIElementGetTypeID() else { return nil }
        let window = unsafeBitCast(rawWindow, to: AXUIElement.self)
        var rawPosition: CFTypeRef?, rawSize: CFTypeRef?
        var position = CGPoint.zero, size = CGSize.zero
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &rawPosition) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &rawSize) == .success,
              let rawPosition, let rawSize,
              AXValueGetValue(unsafeBitCast(rawPosition, to: AXValue.self), .cgPoint, &position),
              AXValueGetValue(unsafeBitCast(rawSize, to: AXValue.self), .cgSize, &size) else { return nil }
        let primaryTop = NSScreen.screens.first?.frame.maxY ?? 0
        return (app.processIdentifier, CGRect(x: position.x, y: primaryTop - position.y - size.height, width: size.width, height: size.height))
    }
    /// Snap a specific app's focused window (used by drag-to-snap) onto the display whose notch showed the zone.
    func apply(_ zone: SnapZone, pid: pid_t, screen: NSScreen? = nil) throws { targetPID = pid; try apply(zone, screen: screen) }
    func apply(_ layout: SnapLayout, screen: NSScreen? = nil) throws { try apply(SnapZone(layout), screen: screen) }
    func requestAccess() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }
    func apply(_ zone: SnapZone, screen target: NSScreen? = nil) throws {
        guard AXIsProcessTrusted() else { requestAccess(); throw RunError.failed("Enable OpenNotch in Privacy & Security → Accessibility, then try again.") }
        guard let pid = targetPID else { throw RunError.failed("Select a window in another app first.") }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        var rawWindow: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &rawWindow) == .success,
              let rawWindow, CFGetTypeID(rawWindow) == AXUIElementGetTypeID() else { throw RunError.failed("This app has no resizable window.") }
        let window = unsafeBitCast(rawWindow, to: AXUIElement.self)
        var rawPosition: CFTypeRef?
        var rawSize: CFTypeRef?
        let positionResult = AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &rawPosition)
        let sizeResult = AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &rawSize)
        var position = CGPoint.zero
        var previousSize = CGSize.zero
        guard positionResult == .success, sizeResult == .success,
              let rawPosition, let rawSize, CFGetTypeID(rawPosition) == AXValueGetTypeID(), CFGetTypeID(rawSize) == AXValueGetTypeID(),
              AXValueGetValue(unsafeBitCast(rawPosition, to: AXValue.self), .cgPoint, &position),
              AXValueGetValue(unsafeBitCast(rawSize, to: AXValue.self), .cgSize, &previousSize) else {
            throw RunError.failed("This app does not expose its window geometry.")
        }
        // AX uses the primary display's upper-left origin; AppKit uses lower-left.
        let primaryTop = NSScreen.screens.first?.frame.maxY ?? 0
        let appKitPoint = CGPoint(x: position.x + 10, y: primaryTop - position.y - 10)
        let screen = target ?? NSScreen.screens.first { $0.frame.contains(appKitPoint) } ?? NSScreen.main ?? NSScreen.screens[0]
        let available = screen.visibleFrame, r = zone.normalized
        let origin = CGPoint(x: available.minX + available.width * r.minX, y: primaryTop - available.maxY + available.height * r.minY)
        let size = CGSize(width: available.width * r.width, height: available.height * r.height)
        undoPlacement = UndoPlacement(window: window, pid: pid, origin: position, size: previousSize); canUndo = true
        try place(window, origin: origin, size: size)
    }
    func undo() throws {
        guard AXIsProcessTrusted() else { requestAccess(); throw RunError.failed("Restore Accessibility access to undo window placement.") }
        guard let placement = undoPlacement else { return }
        guard let app = NSRunningApplication(processIdentifier: placement.pid), !app.isTerminated else {
            undoPlacement = nil; canUndo = false; throw RunError.failed("The original app has closed.")
        }
        try place(placement.window, origin: placement.origin, size: placement.size)
        undoPlacement = nil; canUndo = false
    }
    private func place(_ window: AXUIElement, origin: CGPoint, size: CGSize) throws {
        var origin = origin, size = size
        guard let sizeValue = AXValueCreate(.cgSize, &size), let originValue = AXValueCreate(.cgPoint, &origin) else { throw RunError.failed("Could not encode window placement.") }
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, originValue)
        let resized = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        // A few apps constrain the first move using the old size.
        let moved = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, originValue)
        guard moved == .success && resized == .success else { throw RunError.failed("The app refused that window size or position.") }
    }
}
