import AppKit
import Combine
import IOKit.ps
import IOBluetooth
import Darwin
import ApplicationServices

@MainActor final class SystemService: ObservableObject {
    @Published var cpu = 0.0
    @Published var memory = 0.0
    @Published var storage = 0.0
    @Published var battery: Int?
    @Published var charging = false
    private var previousTicks: (UInt32, UInt32, UInt32, UInt32)?
    func refresh() {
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
                if total > 0 { cpu = (user + system + nice) / total }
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
            memory = min(1, pages * Double(vm_kernel_page_size) / Double(ProcessInfo.processInfo.physicalMemory))
        }
        if let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
           let total = values.volumeTotalCapacity, let available = values.volumeAvailableCapacityForImportantUsage, total > 0 {
            storage = 1 - Double(available) / Double(total)
        }
        if let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] {
            battery = nil
            for source in sources {
                if let item = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any],
                   let current = item[kIOPSCurrentCapacityKey] as? Int,
                   let maximum = item[kIOPSMaxCapacityKey] as? Int, maximum > 0 {
                    battery = Int(Double(current) / Double(maximum) * 100)
                    charging = (item[kIOPSIsChargingKey] as? Bool) ?? false
                    break
                }
            }
        }
    }
}

struct ConnectedDevice: Identifiable {
    var id: String
    var name: String
    var connected: Bool
}
@MainActor final class BluetoothService: ObservableObject {
    @Published var devices: [ConnectedDevice] = []
    @Published var refreshed = false
    func refresh() {
        devices = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).map {
            ConnectedDevice(id: $0.addressString ?? UUID().uuidString, name: $0.name ?? "Bluetooth device", connected: $0.isConnected())
        }.sorted { $0.connected && !$1.connected }
        refreshed = true
    }
}

enum SnapLayout: String, CaseIterable, Identifiable {
    case left, right, thirdLeft, thirdCenter, thirdRight, topLeft, topRight, bottomLeft, bottomRight, maximize
    var id: String { rawValue }
    var title: String {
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
    func requestAccess() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }
    func apply(_ layout: SnapLayout) throws {
        guard AXIsProcessTrusted() else { requestAccess(); throw RunError.failed("Enable OpenNotch in Privacy & Security → Accessibility, then try again.") }
        guard let pid = targetPID else { throw RunError.failed("Select a window in another app first.") }
        let app = AXUIElementCreateApplication(pid)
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
        let screen = NSScreen.screens.first { $0.frame.contains(appKitPoint) } ?? NSScreen.main ?? NSScreen.screens[0]
        let available = screen.visibleFrame, r = layout.normalized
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
