import AppKit
import Darwin
import OrbitCore

struct ProcessIconSnapshot: Sendable {
    let record: ProcessRecord
    let icon: NSImage?
}

/// Samples processes owned by the current user via public `libproc` APIs (`proc_listpids`,
/// `proc_pidinfo`). Uses `mach_timebase_info` to convert Mach time units to nanoseconds on Apple Silicon.
actor ProcessMonitorService {
    private struct PreviousSample {
        let cpuNanoseconds: UInt64
        let pkgIdleWakeups: UInt64
        let interruptWakeups: UInt64
        let diskBytes: UInt64
        let timestamp: TimeInterval
    }

    private var previousSamples: [pid_t: PreviousSample] = [:]
    private let timebaseNumer: UInt64
    private let timebaseDenom: UInt64
    private let logicalCoreCount: Int
    private let currentPID: pid_t

    init() {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        self.timebaseNumer = UInt64(max(1, info.numer))
        self.timebaseDenom = UInt64(max(1, info.denom))
        self.logicalCoreCount = max(1, ProcessInfo.processInfo.processorCount)
        self.currentPID = getpid()
    }

    func sample(runningAppMetadata: [pid_t: (name: String, bundleID: String?, isRegular: Bool)]) -> [ProcessRecord] {
        let now = ProcessInfo.processInfo.systemUptime
        let pids = listAllPIDs()
        var nextSamples: [pid_t: PreviousSample] = [:]
        nextSamples.reserveCapacity(pids.count)

        var records: [ProcessRecord] = []
        records.reserveCapacity(pids.count)

        for pid in pids where pid > 0 {
            var taskInfo = proc_taskinfo()
            let taskSize = Int32(MemoryLayout<proc_taskinfo>.size)
            let readBytes = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &taskInfo, taskSize)
            guard readBytes == taskSize else {
                // Expected for root/system processes without elevated privileges.
                continue
            }

            let rawTotalTime = taskInfo.pti_total_user &+ taskInfo.pti_total_system
            let cpuNanoseconds = machTimeToNanoseconds(rawTotalTime)
            let rusage = resourceUsage(for: pid)
            let pkgIdle = rusage?.ri_pkg_idle_wkups ?? 0
            let intWakeups = rusage?.ri_interrupt_wkups ?? 0
            let diskBytes = (rusage?.ri_diskio_bytesread ?? 0) &+ (rusage?.ri_diskio_byteswritten ?? 0)
            nextSamples[pid] = PreviousSample(
                cpuNanoseconds: cpuNanoseconds,
                pkgIdleWakeups: pkgIdle,
                interruptWakeups: intWakeups,
                diskBytes: diskBytes,
                timestamp: now
            )

            var cpuPercent: Double = 0
            var idleWakeupsPerSec: Double = 0
            var energyImpact: Double = 0
            if let prev = previousSamples[pid] {
                let elapsed = now - prev.timestamp
                cpuPercent = ProcessCPUMath.cpuPercent(
                    previousNanoseconds: prev.cpuNanoseconds,
                    currentNanoseconds: cpuNanoseconds,
                    elapsedSeconds: elapsed,
                    logicalCoreCount: logicalCoreCount
                )
                if elapsed > 0.05 {
                    let idleDelta = pkgIdle >= prev.pkgIdleWakeups ? (pkgIdle - prev.pkgIdleWakeups) : 0
                    let intDelta = intWakeups >= prev.interruptWakeups ? (intWakeups - prev.interruptWakeups) : 0
                    let diskDelta = diskBytes >= prev.diskBytes ? (diskBytes - prev.diskBytes) : 0
                    idleWakeupsPerSec = Double(idleDelta) / elapsed
                    energyImpact = ProcessCPUMath.energyImpact(
                        cpuPercent: cpuPercent,
                        idleWakeupsPerSecond: idleWakeupsPerSec,
                        interruptWakeupsPerSecond: Double(intDelta) / elapsed,
                        diskBytesPerSecond: Double(diskDelta) / elapsed
                    )
                }
            }

            let appMeta = runningAppMetadata[pid]
            let name = appMeta?.name ?? processName(for: pid) ?? "PID \(pid)"
            let status = processStatus(for: pid)
            let memoryFootprint = rusage?.ri_phys_footprint ?? taskInfo.pti_resident_size

            records.append(
                ProcessRecord(
                    id: pid,
                    name: name,
                    bundleIdentifier: appMeta?.bundleID,
                    cpuPercent: cpuPercent,
                    energyImpact: energyImpact,
                    idleWakeupsPerSecond: idleWakeupsPerSec,
                    memoryBytes: memoryFootprint,
                    threadCount: Int(taskInfo.pti_threadnum),
                    status: status,
                    isRegularApp: appMeta?.isRegular ?? false,
                    isCurrentProcess: pid == currentPID
                )
            )
        }

        previousSamples = nextSamples
        return ProcessCPUMath.sort(records, by: .cpu, ascending: false)
    }

    private func machTimeToNanoseconds(_ value: UInt64) -> UInt64 {
        guard timebaseNumer != timebaseDenom else { return value }
        let (product, overflow) = value.multipliedReportingOverflow(by: timebaseNumer)
        if !overflow {
            return product / timebaseDenom
        }
        return (value / timebaseDenom) &* timebaseNumer
    }

    private func listAllPIDs() -> [pid_t] {
        let estimatedBytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard estimatedBytes > 0 else { return [] }
        let capacity = Int(estimatedBytes) / MemoryLayout<pid_t>.size + 64
        var buffer = [pid_t](repeating: 0, count: capacity)
        let bytes = buffer.withUnsafeMutableBytes { ptr in
            proc_listpids(UInt32(PROC_ALL_PIDS), 0, ptr.baseAddress, Int32(ptr.count))
        }
        guard bytes > 0 else { return [] }
        let actualCount = Int(bytes) / MemoryLayout<pid_t>.size
        return Array(buffer.prefix(actualCount))
    }

    private func processName(for pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        let length = proc_name(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return buffer.withUnsafeBufferPointer { ptr in
            guard let base = ptr.baseAddress else { return nil }
            let raw = String(cString: base)
            return raw.isEmpty ? nil : raw
        }
    }

    /// Reads `rusage_info_v4` matching macOS Activity Monitor's memory footprint & Energy Impact counters.
    private func resourceUsage(for pid: pid_t) -> rusage_info_v4? {
        var rusage = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &rusage) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        guard result == 0 else { return nil }
        return rusage
    }

    private func processStatus(for pid: pid_t) -> ProcessRunStatus {
        var bsdInfo = proc_bsdinfo()
        let bsdSize = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, bsdSize) == bsdSize else {
            return .unknown
        }
        switch Int32(bsdInfo.pbi_status) {
        case SRUN: return .running
        case SSLEEP: return .sleeping
        case SSTOP: return .stopped
        case SZOMB: return .zombie
        default: return .unknown
        }
    }
}

@MainActor
enum ProcessActionService {
    private static var iconCache: [pid_t: NSImage?] = [:]
    private static let maxIconCacheEntries = 120

    static func runningAppMetadata() -> [pid_t: (name: String, bundleID: String?, isRegular: Bool)] {
        var result: [pid_t: (name: String, bundleID: String?, isRegular: Bool)] = [:]
        for app in NSWorkspace.shared.runningApplications where !app.isTerminated {
            let name = app.localizedName ?? app.bundleIdentifier ?? "PID \(app.processIdentifier)"
            result[app.processIdentifier] = (name: name, bundleID: app.bundleIdentifier, isRegular: app.activationPolicy == .regular)
        }
        return result
    }

    static func icon(for pid: pid_t) -> NSImage? {
        if let cached = iconCache[pid] {
            return cached
        }
        if iconCache.count >= maxIconCacheEntries {
            iconCache.removeAll(keepingCapacity: true)
        }
        let resolved = NSRunningApplication(processIdentifier: pid)?.icon
        iconCache[pid] = resolved
        return resolved
    }

    static func pruneIconCache(keeping activePIDs: Set<pid_t>) {
        iconCache = iconCache.filter { activePIDs.contains($0.key) }
    }

    static func activate(pid: pid_t) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return false }
        return app.activate(options: [])
    }

    static func terminate(pid: pid_t, force: Bool) -> Bool {
        guard pid > 1, pid != getpid() else { return false }
        if let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated {
            return force ? app.forceTerminate() : app.terminate()
        }
        let signal: Int32 = force ? SIGKILL : SIGTERM
        return kill(pid, signal) == 0
    }
}
