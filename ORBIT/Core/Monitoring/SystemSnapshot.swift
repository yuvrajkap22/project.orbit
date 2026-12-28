import Foundation

public struct CPUTickCounters: Equatable, Sendable {
    public let user: UInt64
    public let system: UInt64
    public let idle: UInt64
    public let nice: UInt64

    public init(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

public struct CPUReading: Equatable, Sendable {
    public let total: Double
    public let user: Double
    public let system: Double
    public let idle: Double

    public init(total: Double, user: Double, system: Double, idle: Double) {
        self.total = Self.clamp(total)
        self.user = Self.clamp(user)
        self.system = Self.clamp(system)
        self.idle = Self.clamp(idle)
    }

    public static let empty = CPUReading(total: 0, user: 0, system: 0, idle: 1)

    /// Computes CPU utilization fractions safely from two Mach tick snapshots.
    /// Returns `nil` when counters have not advanced or wrapped unexpectedly.
    public static func fromDeltas(previous: CPUTickCounters, current: CPUTickCounters) -> CPUReading? {
        guard current.user >= previous.user,
              current.system >= previous.system,
              current.idle >= previous.idle,
              current.nice >= previous.nice else {
            return nil
        }
        let userDelta = current.user - previous.user
        let systemDelta = current.system - previous.system
        let idleDelta = current.idle - previous.idle
        let niceDelta = current.nice - previous.nice
        let totalTicks = userDelta + systemDelta + idleDelta + niceDelta
        guard totalTicks > 0 else { return nil }

        let totalDouble = Double(totalTicks)
        let userFraction = Double(userDelta + niceDelta) / totalDouble
        let systemFraction = Double(systemDelta) / totalDouble
        let idleFraction = Double(idleDelta) / totalDouble
        let activeFraction = Double(userDelta + systemDelta + niceDelta) / totalDouble
        return CPUReading(total: activeFraction, user: userFraction, system: systemFraction, idle: idleFraction)
    }

    private static func clamp(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}

public struct CoreCPUReading: Equatable, Identifiable, Sendable {
    public let id: Int
    public let reading: CPUReading

    public init(id: Int, reading: CPUReading) {
        self.id = id
        self.reading = reading
    }
}

public enum MemoryPressureLevel: String, Equatable, Sendable {
    case normal = "Normal"
    case warning = "Warning"
    case critical = "Critical"
    case unknown = "Unknown"

    /// Maps Darwin `kern.memorystatus_vm_pressure_level` values (1 = normal, 2 = warn, 4 = critical).
    public static func from(kernelLevel: Int32) -> MemoryPressureLevel {
        switch kernelLevel {
        case 1: .normal
        case 2: .warning
        case 4: .critical
        default: .unknown
        }
    }

    public var explanation: String {
        switch self {
        case .normal:
            "macOS has plenty of reclaimable and free memory. Cached pages stay warm intentionally."
        case .warning:
            "Memory is tightening. macOS is compressing inactive pages and may reclaim disk caches."
        case .critical:
            "Memory is heavily constrained. Consider closing unused memory-intensive apps."
        case .unknown:
            "Memory pressure level is unavailable from the kernel."
        }
    }

    public var numericCode: Int {
        switch self {
        case .unknown: 0
        case .normal: 1
        case .warning: 2
        case .critical: 4
        }
    }

    public static func from(numericCode: Int) -> MemoryPressureLevel {
        from(kernelLevel: Int32(numericCode))
    }
}

public struct MemoryReading: Equatable, Sendable {
    public let physicalBytes: UInt64
    public let activeBytes: UInt64
    public let inactiveBytes: UInt64
    public let internalBytes: UInt64
    public let externalBytes: UInt64
    public let wiredBytes: UInt64
    public let compressedBytes: UInt64
    public let purgeableBytes: UInt64
    public let speculativeBytes: UInt64
    public let availableBytes: UInt64
    public let swapUsedBytes: UInt64
    public let pressure: MemoryPressureLevel

    /// Matches Apple Activity Monitor's "App Memory": anonymous internal pages minus purgeable.
    public var appMemoryBytes: UInt64 {
        if internalBytes > 0 {
            return internalBytes >= purgeableBytes ? internalBytes - purgeableBytes : 0
        }
        return activeBytes
    }

    /// Matches Apple Activity Monitor's "Cached Files": file-backed external pages plus purgeable.
    public var cachedFilesBytes: UInt64 {
        externalBytes > 0 ? (externalBytes &+ purgeableBytes) : inactiveBytes
    }

    /// Matches Apple Activity Monitor's "Memory Used": App Memory + Wired + Compressed.
    public var usedBytes: UInt64 {
        appMemoryBytes &+ wiredBytes &+ compressedBytes
    }

    public var utilization: Double {
        physicalBytes == 0 ? 0 : min(Double(usedBytes) / Double(physicalBytes), 1)
    }
    public var freeFraction: Double {
        physicalBytes == 0 ? 0 : min(Double(availableBytes) / Double(physicalBytes), 1)
    }

    public init(
        physicalBytes: UInt64,
        activeBytes: UInt64,
        inactiveBytes: UInt64,
        internalBytes: UInt64 = 0,
        externalBytes: UInt64 = 0,
        wiredBytes: UInt64,
        compressedBytes: UInt64,
        purgeableBytes: UInt64 = 0,
        speculativeBytes: UInt64 = 0,
        availableBytes: UInt64,
        swapUsedBytes: UInt64,
        pressure: MemoryPressureLevel = .unknown
    ) {
        self.physicalBytes = physicalBytes
        self.activeBytes = activeBytes
        self.inactiveBytes = inactiveBytes
        self.internalBytes = internalBytes
        self.externalBytes = externalBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.purgeableBytes = purgeableBytes
        self.speculativeBytes = speculativeBytes
        self.availableBytes = availableBytes
        self.swapUsedBytes = swapUsedBytes
        self.pressure = pressure
    }

    public static let empty = MemoryReading(
        physicalBytes: 0,
        activeBytes: 0,
        inactiveBytes: 0,
        internalBytes: 0,
        externalBytes: 0,
        wiredBytes: 0,
        compressedBytes: 0,
        purgeableBytes: 0,
        speculativeBytes: 0,
        availableBytes: 0,
        swapUsedBytes: 0,
        pressure: .unknown
    )
}

public struct GPUReading: Equatable, Sendable {
    public let name: String?
    public let utilization: Double?
    public let rendererUtilization: Double?
    public let tilerUtilization: Double?
    public let inUseSystemMemoryBytes: UInt64?
    public let allocatedSystemMemoryBytes: UInt64?
    public let recommendedMaxWorkingSetBytes: UInt64?
    public let hasUnifiedMemory: Bool?

    public var isAvailable: Bool {
        utilization != nil || name != nil
    }

    public init(
        name: String? = nil,
        utilization: Double? = nil,
        rendererUtilization: Double? = nil,
        tilerUtilization: Double? = nil,
        inUseSystemMemoryBytes: UInt64? = nil,
        allocatedSystemMemoryBytes: UInt64? = nil,
        recommendedMaxWorkingSetBytes: UInt64? = nil,
        hasUnifiedMemory: Bool? = nil
    ) {
        self.name = name
        self.utilization = utilization.map { min(max($0.isFinite ? $0 : 0, 0), 1) }
        self.rendererUtilization = rendererUtilization.map { min(max($0.isFinite ? $0 : 0, 0), 1) }
        self.tilerUtilization = tilerUtilization.map { min(max($0.isFinite ? $0 : 0, 0), 1) }
        self.inUseSystemMemoryBytes = inUseSystemMemoryBytes
        self.allocatedSystemMemoryBytes = allocatedSystemMemoryBytes
        self.recommendedMaxWorkingSetBytes = recommendedMaxWorkingSetBytes
        self.hasUnifiedMemory = hasUnifiedMemory
    }

    public static let unavailable = GPUReading()
}

public struct ThermalReading: Equatable, Sendable {
    public let cpuTemperatureCelsius: Double?
    public let gpuTemperatureCelsius: Double?
    public let batteryTemperatureCelsius: Double?
    public let nandTemperatureCelsius: Double?

    public var isAvailable: Bool {
        cpuTemperatureCelsius != nil
            || gpuTemperatureCelsius != nil
            || batteryTemperatureCelsius != nil
            || nandTemperatureCelsius != nil
    }

    public init(
        cpuTemperatureCelsius: Double? = nil,
        gpuTemperatureCelsius: Double? = nil,
        batteryTemperatureCelsius: Double? = nil,
        nandTemperatureCelsius: Double? = nil
    ) {
        self.cpuTemperatureCelsius = Self.sanitize(cpuTemperatureCelsius)
        self.gpuTemperatureCelsius = Self.sanitize(gpuTemperatureCelsius)
        self.batteryTemperatureCelsius = Self.sanitize(batteryTemperatureCelsius)
        self.nandTemperatureCelsius = Self.sanitize(nandTemperatureCelsius)
    }

    private static func sanitize(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0, value < 130 else { return nil }
        return value
    }

    public static let unavailable = ThermalReading()
}

public struct SystemSnapshot: Equatable, Sendable {
    public let capturedAt: Date
    public let cpu: CPUReading
    public let perCoreCPU: [CoreCPUReading]
    public let memory: MemoryReading
    public let gpu: GPUReading
    public let thermals: ThermalReading
    public let network: NetworkReading
    public let battery: BatteryReading
    public let diskVolume: DiskVolumeSnapshot
    public let uptimeSeconds: TimeInterval
    public let loadAverage1m: Double?
    public let loadAverage5m: Double?
    public let loadAverage15m: Double?
    public let isWarm: Bool

    public init(
        capturedAt: Date,
        cpu: CPUReading,
        perCoreCPU: [CoreCPUReading] = [],
        memory: MemoryReading,
        gpu: GPUReading = .unavailable,
        thermals: ThermalReading = .unavailable,
        network: NetworkReading = .empty,
        battery: BatteryReading = .desktopAC,
        diskVolume: DiskVolumeSnapshot = .empty,
        uptimeSeconds: TimeInterval = 0,
        loadAverage1m: Double? = nil,
        loadAverage5m: Double? = nil,
        loadAverage15m: Double? = nil,
        isWarm: Bool = true
    ) {
        self.capturedAt = capturedAt
        self.cpu = cpu
        self.perCoreCPU = perCoreCPU
        self.memory = memory
        self.gpu = gpu
        self.thermals = thermals
        self.network = network
        self.battery = battery
        self.diskVolume = diskVolume
        self.uptimeSeconds = uptimeSeconds
        self.loadAverage1m = loadAverage1m
        self.loadAverage5m = loadAverage5m
        self.loadAverage15m = loadAverage15m
        self.isWarm = isWarm
    }

    public static let empty = SystemSnapshot(
        capturedAt: .now,
        cpu: .empty,
        perCoreCPU: [],
        memory: .empty,
        gpu: .unavailable,
        thermals: .unavailable,
        network: .empty,
        battery: .desktopAC,
        diskVolume: .empty,
        isWarm: false
    )
}
