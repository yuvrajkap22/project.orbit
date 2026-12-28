import Foundation
import Darwin
import OrbitCore

/// Optional read-only Apple Silicon thermal sensor reader using dynamic `dlsym` lookups
/// against `IOKit.framework`'s `IOHIDEventSystemClient` temperature sensors.
/// Requires zero root privileges or helper daemons, links no private frameworks, and
/// gracefully returns `.unavailable` if sensors cannot be read on a given macOS version or chip.
final class ThermalMetricsService: @unchecked Sendable {
    private typealias CreateClientFn = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
    private typealias SetMatchingFn = @convention(c) (CFTypeRef, CFDictionary) -> Void
    private typealias CopyServicesFn = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
    private typealias CopyPropFn = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
    private typealias CopyEventFn = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    private typealias GetFloatFn = @convention(c) (CFTypeRef, Int32) -> Double

    private static let temperatureEventType: Int64 = 15
    private static let temperatureField: Int32 = 15 << 16

    private let handle: UnsafeMutableRawPointer?
    private let createClient: CreateClientFn?
    private let setMatching: SetMatchingFn?
    private let copyServices: CopyServicesFn?
    private let copyProp: CopyPropFn?
    private let copyEvent: CopyEventFn?
    private let getFloat: GetFloatFn?
    private var cachedClient: CFTypeRef?

    init() {
        let lib = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY)
        self.handle = lib
        if let lib {
            self.createClient = dlsym(lib, "IOHIDEventSystemClientCreate").map { unsafeBitCast($0, to: CreateClientFn.self) }
            self.setMatching = dlsym(lib, "IOHIDEventSystemClientSetMatching").map { unsafeBitCast($0, to: SetMatchingFn.self) }
            self.copyServices = dlsym(lib, "IOHIDEventSystemClientCopyServices").map { unsafeBitCast($0, to: CopyServicesFn.self) }
            self.copyProp = dlsym(lib, "IOHIDServiceClientCopyProperty").map { unsafeBitCast($0, to: CopyPropFn.self) }
            self.copyEvent = dlsym(lib, "IOHIDServiceClientCopyEvent").map { unsafeBitCast($0, to: CopyEventFn.self) }
            self.getFloat = dlsym(lib, "IOHIDEventGetFloatValue").map { unsafeBitCast($0, to: GetFloatFn.self) }
        } else {
            self.createClient = nil
            self.setMatching = nil
            self.copyServices = nil
            self.copyProp = nil
            self.copyEvent = nil
            self.getFloat = nil
        }
    }

    deinit {
        cachedClient = nil
        if let handle {
            dlclose(handle)
        }
    }

    func sample() -> ThermalReading {
        guard let createClient,
              let setMatching,
              let copyServices,
              let copyProp,
              let copyEvent,
              let getFloat else {
            return .unavailable
        }

        let client: CFTypeRef
        if let existing = cachedClient {
            client = existing
        } else if let created = createClient(kCFAllocatorDefault)?.takeRetainedValue() {
            // Apple Vendor Temperature Sensor HID usage page (0xff00 / 0x0005).
            setMatching(created, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 0x0005] as CFDictionary)
            cachedClient = created
            client = created
        } else {
            return .unavailable
        }

        guard let cfServices = copyServices(client)?.takeRetainedValue() else {
            return .unavailable
        }
        let services = cfServices as [CFTypeRef]
        guard !services.isEmpty else {
            return .unavailable
        }

        var cpuTemps: [Double] = []
        var gpuTemps: [Double] = []
        var batteryTemps: [Double] = []
        var nandTemps: [Double] = []

        for service in services {
            guard let propRef = copyProp(service, "Product" as CFString)?.takeRetainedValue(),
                  let product = propRef as? String,
                  let event = copyEvent(service, Self.temperatureEventType, 0, 0)?.takeRetainedValue() else {
                continue
            }
            let temp = getFloat(event, Self.temperatureField)
            guard temp.isFinite, temp > 0, temp < 130 else { continue }

            let lower = product.lowercased()
            if lower.contains("gas gauge battery") || lower.contains("battery") {
                batteryTemps.append(temp)
            } else if lower.contains("nand") {
                nandTemps.append(temp)
            } else if lower.contains("pmu2 tdie") || lower.contains("gpu mtr") {
                gpuTemps.append(temp)
            } else if lower.contains("pmu tdie") || lower.contains("pacc") || lower.contains("eacc") || lower.contains("soc mtr") {
                cpuTemps.append(temp)
            }
        }

        return ThermalReading(
            cpuTemperatureCelsius: Self.average(cpuTemps),
            gpuTemperatureCelsius: Self.average(gpuTemps),
            batteryTemperatureCelsius: Self.average(batteryTemps),
            nandTemperatureCelsius: Self.average(nandTemps)
        )
    }

    private static func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }
}
