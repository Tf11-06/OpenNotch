import Foundation
import IOKit

/// Reads the on-die temperature sensors of Apple silicon Macs. macOS has no public API for this, so it uses the
/// same private HID sensor service the system's own tools use (no special permission, no helper). Where the
/// service or its sensors are missing (Intel Macs, future macOS) every call returns nil and the tile says N/A.
/// Only sampled while the System module is open.
enum Thermals {
    struct Reading {
        /// Average across the CPU/SoC die sensors, in °C.
        var average: Double
        /// The hottest die sensor, in °C.
        var hottest: Double
    }

    private typealias Create = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
    private typealias SetMatching = @convention(c) (CFTypeRef, CFDictionary) -> Void
    private typealias CopyServices = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
    private typealias CopyProperty = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
    private typealias CopyEvent = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    private typealias FloatValue = @convention(c) (CFTypeRef, Int32) -> Double

    private struct Api {
        let client: CFTypeRef
        let copyServices: CopyServices, copyProperty: CopyProperty, copyEvent: CopyEvent, floatValue: FloatValue
    }
    private static let api: Api? = {
        guard let handle = dlopen(nil, RTLD_NOW),
              let create = dlsym(handle, "IOHIDEventSystemClientCreate"), let match = dlsym(handle, "IOHIDEventSystemClientSetMatching"),
              let services = dlsym(handle, "IOHIDEventSystemClientCopyServices"), let property = dlsym(handle, "IOHIDServiceClientCopyProperty"),
              let event = dlsym(handle, "IOHIDServiceClientCopyEvent"), let value = dlsym(handle, "IOHIDEventGetFloatValue"),
              let client = unsafeBitCast(create, to: Create.self)(kCFAllocatorDefault)?.takeRetainedValue() else { return nil }
        unsafeBitCast(match, to: SetMatching.self)(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        return Api(client: client, copyServices: unsafeBitCast(services, to: CopyServices.self), copyProperty: unsafeBitCast(property, to: CopyProperty.self),
                   copyEvent: unsafeBitCast(event, to: CopyEvent.self), floatValue: unsafeBitCast(value, to: FloatValue.self))
    }()

    static func read() -> Reading? {
        guard let api, let services = api.copyServices(api.client)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        var dies: [Double] = []
        for service in services {
            guard let name = api.copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String, name.contains("tdie"),
                  let event = api.copyEvent(service, 15, 0, 0)?.takeRetainedValue() else { continue }   // 15 = temperature event
            let celsius = api.floatValue(event, 15 << 16)
            if celsius > 0, celsius < 130 { dies.append(celsius) }   // failed sensors report about -9200
        }
        guard !dies.isEmpty else { return nil }
        return Reading(average: dies.reduce(0, +) / Double(dies.count), hottest: dies.max() ?? 0)
    }

    /// macOS's own summary of heat pressure, which also works where the sensors don't.
    static var pressure: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "Normal"
        case .fair: return "Warm"
        case .serious: return "Hot"
        case .critical: return "Critical"
        @unknown default: return "Normal"
        }
    }
}
