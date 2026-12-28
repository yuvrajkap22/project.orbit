import Foundation
import Darwin
import OrbitCore

/// Single actor owning aggregate CPU deltas, per-core CPU deltas, memory snapshots, and GPU stats.
/// Sharing one snapshot prevents duplicate Mach/IOKit polling across views and the menu bar.
actor SystemMetricsCollector {
    private var previousCPUTicks: CPUTickCounters?
    private var previousPerCoreTicks: [CPUTickCounters] = []
    private let memoryService = MemoryMetricsService()
    private let gpuService = GPUMetricsService()
    private let thermalService = ThermalMetricsService()
    private let networkService = NetworkMetricsService()
    private let batteryService = BatteryMetricsService()
    private var cachedDiskVolume = DiskVolumeSnapshot.empty
    private var sampleCounter = 0

    func resetAfterWake() async {
        previousCPUTicks = nil
        previousPerCoreTicks.removeAll()
        await networkService.resetBaseline()
    }

    func sample() async -> SystemSnapshot {
        sampleCounter += 1
        let (cpu, isWarm) = sampleCPU()
        let perCore = samplePerCoreCPU()
        let memory = memoryService.sample()
        let gpu = gpuService.sample()
        let thermals = thermalService.sample()
        let network = await networkService.sample()
        let battery = batteryService.sample(temperatureCelsius: thermals.batteryTemperatureCelsius)
        if sampleCounter == 1 || sampleCounter % 10 == 0 {
            cachedDiskVolume = DiskAnalyzerService.volumeSnapshot()
        }
        var loads: [Double] = [0, 0, 0]
        let loadCount = getloadavg(&loads, 3)
        return SystemSnapshot(
            capturedAt: .now,
            cpu: cpu,
            perCoreCPU: perCore,
            memory: memory,
            gpu: gpu,
            thermals: thermals,
            network: network,
            battery: battery,
            diskVolume: cachedDiskVolume,
            uptimeSeconds: ProcessInfo.processInfo.systemUptime,
            loadAverage1m: loadCount >= 1 ? loads[0] : nil,
            loadAverage5m: loadCount >= 2 ? loads[1] : nil,
            loadAverage15m: loadCount >= 3 ? loads[2] : nil,
            isWarm: isWarm
        )
    }

    private func sampleCPU() -> (CPUReading, Bool) {
        var load = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            OrbitLogger.monitoring.error("host_statistics(HOST_CPU_LOAD_INFO) failed with status \(result)")
            return (.empty, false)
        }

        let current = CPUTickCounters(
            user: UInt64(load.cpu_ticks.0),
            system: UInt64(load.cpu_ticks.1),
            idle: UInt64(load.cpu_ticks.2),
            nice: UInt64(load.cpu_ticks.3)
        )
        defer { previousCPUTicks = current }

        guard let previous = previousCPUTicks,
              let reading = CPUReading.fromDeltas(previous: previous, current: current) else {
            return (.empty, false)
        }
        return (reading, true)
    }

    private func samplePerCoreCPU() -> [CoreCPUReading] {
        var processorCount: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let status = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &processorCount,
            &cpuInfo,
            &numCPUInfo
        )
        guard status == KERN_SUCCESS, let info = cpuInfo else {
            return []
        }

        // Critical: release kernel-allocated VM pages on every sample to prevent memory leaks.
        defer {
            let byteSize = vm_size_t(numCPUInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), byteSize)
        }

        let count = Int(processorCount)
        let stride = Int(CPU_STATE_MAX)
        var currentTicks: [CPUTickCounters] = []
        currentTicks.reserveCapacity(count)

        for core in 0..<count {
            let base = core * stride
            guard base + Int(CPU_STATE_NICE) < Int(numCPUInfo) else { break }
            let user = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            let system = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            let idle = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            let nice = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
            currentTicks.append(CPUTickCounters(user: user, system: system, idle: idle, nice: nice))
        }

        defer { previousPerCoreTicks = currentTicks }

        guard previousPerCoreTicks.count == currentTicks.count else {
            return []
        }

        var readings: [CoreCPUReading] = []
        readings.reserveCapacity(currentTicks.count)
        for index in 0..<currentTicks.count {
            let delta = CPUReading.fromDeltas(previous: previousPerCoreTicks[index], current: currentTicks[index]) ?? .empty
            readings.append(CoreCPUReading(id: index, reading: delta))
        }
        return readings
    }
}
