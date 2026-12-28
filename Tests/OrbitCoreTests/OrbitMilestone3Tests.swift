import XCTest
@testable import OrbitCore

final class OrbitMilestone3Tests: XCTestCase {
    func testMemoryPressureMappingAndExplanations() {
        XCTAssertEqual(MemoryPressureLevel.from(kernelLevel: 1), .normal)
        XCTAssertEqual(MemoryPressureLevel.from(kernelLevel: 2), .warning)
        XCTAssertEqual(MemoryPressureLevel.from(kernelLevel: 4), .critical)
        XCTAssertEqual(MemoryPressureLevel.from(kernelLevel: 99), .unknown)

        for level in [MemoryPressureLevel.normal, .warning, .critical, .unknown] {
            XCTAssertFalse(level.explanation.isEmpty)
            XCTAssertEqual(MemoryPressureLevel.from(numericCode: level.numericCode), level)
        }
    }

    func testGPUReadingAvailabilityAndClamping() {
        XCTAssertFalse(GPUReading.unavailable.isAvailable)
        XCTAssertNil(GPUReading.unavailable.utilization)

        let partial = GPUReading(name: "Apple M2", utilization: 1.45)
        XCTAssertTrue(partial.isAvailable)
        XCTAssertEqual(partial.utilization ?? -1, 1.0, accuracy: 0.0001)

        let namedOnly = GPUReading(name: "Apple M2")
        XCTAssertTrue(namedOnly.isAvailable)
        XCTAssertNil(namedOnly.utilization)
    }

    func testProcessCPUMathAndSafety() {
        let pct = ProcessCPUMath.cpuPercent(
            previousNanoseconds: 1_000_000_000,
            currentNanoseconds: 1_500_000_000,
            elapsedSeconds: 2.0,
            logicalCoreCount: 8
        )
        XCTAssertEqual(pct, 25.0, accuracy: 0.001)

        // Multi-threaded process consuming 2 full cores over 1s = 200%
        let multi = ProcessCPUMath.cpuPercent(
            previousNanoseconds: 0,
            currentNanoseconds: 2_000_000_000,
            elapsedSeconds: 1.0,
            logicalCoreCount: 8
        )
        XCTAssertEqual(multi, 200.0, accuracy: 0.001)

        // Regression or zero elapsed returns 0 safely
        XCTAssertEqual(ProcessCPUMath.cpuPercent(previousNanoseconds: 500, currentNanoseconds: 100, elapsedSeconds: 1.0), 0)
        XCTAssertEqual(ProcessCPUMath.cpuPercent(previousNanoseconds: 0, currentNanoseconds: 100, elapsedSeconds: 0), 0)
    }

    func testProcessSortingAndProtectionFlags() {
        let kernel = ProcessRecord(id: 1, name: "launchd", bundleIdentifier: nil, cpuPercent: 0.5, memoryBytes: 50, threadCount: 4, status: .running, isRegularApp: false, isCurrentProcess: false)
        let current = ProcessRecord(id: 200, name: "ORBIT", bundleIdentifier: "com.orbit.utility", cpuPercent: 2.0, memoryBytes: 100, threadCount: 6, status: .running, isRegularApp: true, isCurrentProcess: true)
        let app = ProcessRecord(id: 300, name: "Safari", bundleIdentifier: "com.apple.Safari", cpuPercent: 18.0, memoryBytes: 500, threadCount: 12, status: .sleeping, isRegularApp: true, isCurrentProcess: false)

        XCTAssertTrue(kernel.isProtected)
        XCTAssertTrue(current.isProtected)
        XCTAssertFalse(app.isProtected)

        let byCPU = ProcessCPUMath.sort([kernel, current, app], by: .cpu, ascending: false)
        XCTAssertEqual(byCPU.map(\.name), ["Safari", "ORBIT", "launchd"])

        let byName = ProcessCPUMath.sort([kernel, current, app], by: .name, ascending: true)
        XCTAssertEqual(byName.map(\.name), ["launchd", "ORBIT", "Safari"])

        let byPID = ProcessCPUMath.sort([app, kernel, current], by: .pid, ascending: true)
        XCTAssertEqual(byPID.map(\.id), [1, 200, 300])
    }

    func testMenuBarConfigurationOrderingAndPersistence() {
        var config = MenuBarConfiguration.default
        XCTAssertEqual(config.activeOrderedWidgets, [.cpu, .memory])

        config.moveWidget(at: 1, offset: -1)
        XCTAssertEqual(config.activeOrderedWidgets, [.memory, .cpu])

        config.moveWidget(at: 0, offset: -1) // Out-of-bounds no-op
        XCTAssertEqual(config.activeOrderedWidgets, [.memory, .cpu])

        config.setEnabled(true, for: .gpu)
        XCTAssertEqual(config.activeOrderedWidgets, [.memory, .cpu, .gpu])

        config.format = .iconOnly
        XCTAssertTrue(config.activeOrderedWidgets.isEmpty)

        config.showInlineStats = false
        XCTAssertTrue(config.activeOrderedWidgets.isEmpty)

        config.showInlineStats = true
        config.format = .expanded
        let encoded = config.encodedString()
        let decoded = MenuBarConfiguration.decoded(from: encoded)
        XCTAssertEqual(decoded, config)

        // Legacy JSON missing `showInlineStats` should decode safely with compact default.
        let legacyJSON = #"{"orderedWidgets":["cpu","memory","gpu"],"enabledWidgets":["cpu","memory"],"format":"Compact","showDecimals":false}"#
        let legacy = MenuBarConfiguration.decoded(from: legacyJSON)
        XCTAssertTrue(legacy.showInlineStats)
        XCTAssertEqual(legacy.activeOrderedWidgets, [.cpu, .memory])

        // Widget symbols must be crisp SF Symbol icons rather than letter prefixes.
        XCTAssertEqual(MenuBarWidgetKind.cpu.symbol, "cpu")
        XCTAssertEqual(MenuBarWidgetKind.memory.symbol, "memorychip")
        XCTAssertEqual(MenuBarWidgetKind.gpu.symbol, "cube.transparent")

        let fallback = MenuBarConfiguration.decoded(from: "{bad json")
        XCTAssertEqual(fallback, .default)
    }

    func testHostInfoTopologySummary() {
        let appleSilicon = OrbitHostInfo(
            chipName: "Apple M2",
            logicalCoreCount: 8,
            physicalCoreCount: 8,
            performanceCoreCount: 4,
            efficiencyCoreCount: 4,
            osVersion: "27.3",
            architecture: "arm64",
            physicalMemoryBytes: 16_000_000_000,
            appVersion: "0.1.0",
            buildNumber: "1"
        )
        XCTAssertEqual(appleSilicon.topologySummary, "8 cores (4P + 4E)")
    }

    func testSQLiteMetricsHistoryStoreLifecycle() async {
        let store = MetricsHistoryStore(inMemory: true, retentionPolicy: .oneHour)
        let base = Date(timeIntervalSince1970: 1_800_000_000)

        let oldSample = HistorySample(
            timestamp: base.addingTimeInterval(-7_200),
            cpuTotal: 0.1, cpuUser: 0.08, cpuSystem: 0.02,
            memoryUsedBytes: 4_000, memoryPhysicalBytes: 10_000,
            swapUsedBytes: 0, pressureLevel: .normal, gpuUtilization: nil
        )
        await store.append(oldSample)

        for idx in 0..<10 {
            let sample = HistorySample(
                timestamp: base.addingTimeInterval(Double(idx * 10)),
                cpuTotal: Double(idx) * 0.08,
                cpuUser: 0.05,
                cpuSystem: 0.03,
                memoryUsedBytes: 5_000,
                memoryPhysicalBytes: 10_000,
                swapUsedBytes: 500,
                pressureLevel: .warning,
                gpuUtilization: 0.26
            )
            await store.append(sample)
        }

        let beforePrune = await store.sampleCount()
        XCTAssertEqual(beforePrune, 11)

        await store.prune(now: base.addingTimeInterval(100))
        let afterPrune = await store.sampleCount()
        XCTAssertEqual(afterPrune, 10)

        let recent = await store.query(range: .fiveMinutes, now: base.addingTimeInterval(100), maxPoints: 5)
        XCTAssertEqual(recent.count, 5)
        XCTAssertEqual(recent.first?.pressureLevel, .warning)
        XCTAssertEqual(recent.first?.gpuUtilization ?? -1, 0.26, accuracy: 0.0001)
        XCTAssertNil(recent.first?.networkDownBps)

        await store.clear()
        let cleared = await store.sampleCount()
        XCTAssertEqual(cleared, 0)
    }
}
