import Foundation
import Darwin
import OrbitCore

/// Samples macOS VM memory statistics, swap usage, and kernel memory pressure via public APIs.
/// Never labels inactive/cached pages as wasted and never attempts fake RAM-clearing.
struct MemoryMetricsService: Sendable {
    func sample() -> MemoryReading {
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            OrbitLogger.monitoring.error("host_statistics64(HOST_VM_INFO64) failed with status \(result)")
            return .empty
        }
        let page = UInt64(pageSize)
        return MemoryReading(
            physicalBytes: ProcessInfo.processInfo.physicalMemory,
            activeBytes: UInt64(stats.active_count) * page,
            inactiveBytes: UInt64(stats.inactive_count) * page,
            internalBytes: UInt64(stats.internal_page_count) * page,
            externalBytes: UInt64(stats.external_page_count) * page,
            wiredBytes: UInt64(stats.wire_count) * page,
            compressedBytes: UInt64(stats.compressor_page_count) * page,
            purgeableBytes: UInt64(stats.purgeable_count) * page,
            speculativeBytes: UInt64(stats.speculative_count) * page,
            availableBytes: UInt64(stats.free_count) * page,
            swapUsedBytes: sampleSwapUsedBytes(),
            pressure: samplePressureLevel()
        )
    }

    private func sampleSwapUsedBytes() -> UInt64 {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else {
            return 0
        }
        return usage.xsu_used
    }

    private func samplePressureLevel() -> MemoryPressureLevel {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else {
            return .unknown
        }
        return MemoryPressureLevel.from(kernelLevel: level)
    }
}
