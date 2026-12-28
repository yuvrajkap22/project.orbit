import Foundation
import IOKit
import Metal
import OrbitCore

/// Reads GPU device info from Metal and live utilization statistics from public `IOAccelerator`
/// registry properties. Never fabricates data or substitutes CPU readings when a field is absent.
struct GPUMetricsService: Sendable {
    private let deviceName: String?
    private let recommendedMaxWorkingSet: UInt64?
    private let hasUnifiedMemory: Bool?

    init() {
        if let device = MTLCreateSystemDefaultDevice() {
            self.deviceName = device.name
            self.recommendedMaxWorkingSet = device.recommendedMaxWorkingSetSize
            self.hasUnifiedMemory = device.hasUnifiedMemory
        } else {
            self.deviceName = nil
            self.recommendedMaxWorkingSet = nil
            self.hasUnifiedMemory = nil
        }
    }

    func sample() -> GPUReading {
        var deviceUtil: Double?
        var rendererUtil: Double?
        var tilerUtil: Double?
        var inUseMemory: UInt64?
        var allocMemory: UInt64?

        var iterator: io_iterator_t = 0
        let status = IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator)
        if status == KERN_SUCCESS {
            defer { IOObjectRelease(iterator) }
            var service = IOIteratorNext(iterator)
            while service != 0 {
                defer {
                    IOObjectRelease(service)
                    service = IOIteratorNext(iterator)
                }
                var unmanagedProps: Unmanaged<CFMutableDictionary>?
                guard IORegistryEntryCreateCFProperties(service, &unmanagedProps, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                      let properties = unmanagedProps?.takeRetainedValue() as? [String: Any],
                      let stats = properties["PerformanceStatistics"] as? [String: Any] else {
                    continue
                }

                if deviceUtil == nil, let pct = Self.doubleValue(stats["Device Utilization %"]) {
                    deviceUtil = pct / 100.0
                }
                if rendererUtil == nil, let pct = Self.doubleValue(stats["Renderer Utilization %"]) {
                    rendererUtil = pct / 100.0
                }
                if tilerUtil == nil, let pct = Self.doubleValue(stats["Tiler Utilization %"]) {
                    tilerUtil = pct / 100.0
                }
                if inUseMemory == nil, let bytes = Self.uint64Value(stats["In use system memory"]) {
                    inUseMemory = bytes
                }
                if allocMemory == nil, let bytes = Self.uint64Value(stats["Alloc system memory"]) {
                    allocMemory = bytes
                }

                if deviceUtil != nil { break }
            }
        }

        return GPUReading(
            name: deviceName,
            utilization: deviceUtil,
            rendererUtilization: rendererUtil,
            tilerUtilization: tilerUtil,
            inUseSystemMemoryBytes: inUseMemory,
            allocatedSystemMemoryBytes: allocMemory,
            recommendedMaxWorkingSetBytes: recommendedMaxWorkingSet,
            hasUnifiedMemory: hasUnifiedMemory
        )
    }

    private static func doubleValue(_ any: Any?) -> Double? {
        if let number = any as? NSNumber { return number.doubleValue }
        return nil
    }

    private static func uint64Value(_ any: Any?) -> UInt64? {
        if let number = any as? NSNumber, number.int64Value >= 0 {
            return number.uint64Value
        }
        return nil
    }
}
