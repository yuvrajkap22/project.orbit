import Foundation

public enum ProcessRunStatus: String, Equatable, Sendable {
    case running = "Running"
    case sleeping = "Sleeping"
    case stopped = "Stopped"
    case zombie = "Zombie"
    case unknown = "Active"
}

public struct ProcessRecord: Equatable, Identifiable, Sendable {
    public let id: Int32
    public let name: String
    public let bundleIdentifier: String?
    /// CPU consumption in percentage points (e.g. `12.4` = 12.4% of a single core).
    public let cpuPercent: Double
    /// Activity Monitor-style Energy Impact score computed from kernel `rusage_info_v4`
    /// CPU time, package idle wakeups, interrupt wakeups, and disk I/O deltas.
    public let energyImpact: Double
    /// Platform package idle wakeups per second (major contributor to battery drain).
    public let idleWakeupsPerSecond: Double
    public let memoryBytes: UInt64
    public let threadCount: Int
    public let status: ProcessRunStatus
    public let isRegularApp: Bool
    public let isCurrentProcess: Bool

    public var isProtected: Bool {
        id <= 1 || isCurrentProcess
    }

    public init(
        id: Int32,
        name: String,
        bundleIdentifier: String?,
        cpuPercent: Double,
        energyImpact: Double = 0,
        idleWakeupsPerSecond: Double = 0,
        memoryBytes: UInt64,
        threadCount: Int,
        status: ProcessRunStatus,
        isRegularApp: Bool,
        isCurrentProcess: Bool
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.cpuPercent = max(0, cpuPercent.isFinite ? cpuPercent : 0)
        self.energyImpact = max(0, energyImpact.isFinite ? energyImpact : 0)
        self.idleWakeupsPerSecond = max(0, idleWakeupsPerSecond.isFinite ? idleWakeupsPerSecond : 0)
        self.memoryBytes = memoryBytes
        self.threadCount = max(0, threadCount)
        self.status = status
        self.isRegularApp = isRegularApp
        self.isCurrentProcess = isCurrentProcess
    }
}

public enum ProcessSortField: String, CaseIterable, Identifiable, Sendable {
    case cpu = "CPU"
    case energy = "Energy"
    case memory = "Memory"
    case name = "Name"
    case pid = "PID"

    public var id: String { rawValue }
}

public enum ProcessCPUMath {
    /// Calculates single-core-relative CPU% from two cumulative CPU time counters in nanoseconds.
    /// Returns 0 on counter regression or non-positive elapsed interval.
    public static func cpuPercent(
        previousNanoseconds: UInt64,
        currentNanoseconds: UInt64,
        elapsedSeconds: Double,
        logicalCoreCount: Int = 1
    ) -> Double {
        guard currentNanoseconds >= previousNanoseconds,
              elapsedSeconds.isFinite,
              elapsedSeconds > 0.001 else {
            return 0
        }
        let deltaSeconds = Double(currentNanoseconds - previousNanoseconds) / 1_000_000_000.0
        let rawPercent = (deltaSeconds / elapsedSeconds) * 100.0
        let maxPercent = Double(max(1, logicalCoreCount)) * 100.0
        return min(max(rawPercent, 0), maxPercent)
    }

    /// Computes an Activity Monitor-style Energy Impact score from real kernel `rusage_info_v4` deltas.
    public static func energyImpact(
        cpuPercent: Double,
        idleWakeupsPerSecond: Double,
        interruptWakeupsPerSecond: Double,
        diskBytesPerSecond: Double
    ) -> Double {
        let safeCPU = max(0, cpuPercent.isFinite ? cpuPercent : 0)
        let safeIdle = max(0, idleWakeupsPerSecond.isFinite ? idleWakeupsPerSecond : 0)
        let safeInt = max(0, interruptWakeupsPerSecond.isFinite ? interruptWakeupsPerSecond : 0)
        let safeDiskMB = max(0, diskBytesPerSecond.isFinite ? diskBytesPerSecond : 0) / 1_000_000.0
        return safeCPU + (safeIdle * 0.50) + (safeInt * 0.05) + (safeDiskMB * 0.25)
    }

    public static func sort(
        _ records: [ProcessRecord],
        by field: ProcessSortField,
        ascending: Bool
    ) -> [ProcessRecord] {
        records.sorted { lhs, rhs in
            let comparison: ComparisonResult
            switch field {
            case .cpu:
                if lhs.cpuPercent == rhs.cpuPercent {
                    comparison = lhs.memoryBytes == rhs.memoryBytes ? .orderedSame : (lhs.memoryBytes < rhs.memoryBytes ? .orderedAscending : .orderedDescending)
                } else {
                    comparison = lhs.cpuPercent < rhs.cpuPercent ? .orderedAscending : .orderedDescending
                }
            case .energy:
                if lhs.energyImpact == rhs.energyImpact {
                    comparison = lhs.cpuPercent == rhs.cpuPercent ? .orderedSame : (lhs.cpuPercent < rhs.cpuPercent ? .orderedAscending : .orderedDescending)
                } else {
                    comparison = lhs.energyImpact < rhs.energyImpact ? .orderedAscending : .orderedDescending
                }
            case .memory:
                comparison = lhs.memoryBytes == rhs.memoryBytes ? .orderedSame : (lhs.memoryBytes < rhs.memoryBytes ? .orderedAscending : .orderedDescending)
            case .name:
                comparison = lhs.name.localizedStandardCompare(rhs.name)
            case .pid:
                comparison = lhs.id == rhs.id ? .orderedSame : (lhs.id < rhs.id ? .orderedAscending : .orderedDescending)
            }
            if comparison == .orderedSame {
                return lhs.id < rhs.id
            }
            return ascending ? comparison == .orderedAscending : comparison == .orderedDescending
        }
    }
}
