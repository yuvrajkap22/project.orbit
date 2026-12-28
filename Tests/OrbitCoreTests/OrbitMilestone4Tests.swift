import XCTest
@testable import OrbitCore

final class OrbitMilestone4Tests: XCTestCase {
    func testNetworkRateMathHandlesWrapAndResetSafely() {
        XCTAssertEqual(NetworkRateMath.safeDelta(previous: 1_000, current: 5_000), 4_000)
        XCTAssertEqual(
            NetworkRateMath.bytesPerSecond(previous: 0, current: 2_000_000, elapsedSeconds: 2.0),
            1_000_000,
            accuracy: 0.01
        )

        // 32-bit unsigned counter wrap around UInt32.max
        let wrapped = NetworkRateMath.safeDelta(previous: UInt64(UInt32.max) - 500, current: 499)
        XCTAssertEqual(wrapped, 1_000)

        // Huge drop (interface reset) returns nil safely rather than overflowing
        XCTAssertNil(NetworkRateMath.safeDelta(previous: 1_000_000_000, current: 10))
        XCTAssertEqual(NetworkRateMath.bytesPerSecond(previous: 1_000, current: 2_000, elapsedSeconds: 0.01), 0)
    }

    func testBatteryReadingDesktopAndValidation() {
        XCTAssertFalse(BatteryReading.desktopAC.hasInternalBattery)
        XCTAssertNil(BatteryReading.desktopAC.chargeFraction)
        XCTAssertEqual(BatteryReading.desktopAC.chargingState, .noBattery)

        let laptop = BatteryReading(
            hasInternalBattery: true,
            chargeFraction: 1.4,
            chargingState: .discharging,
            powerSource: .battery,
            isLowPowerModeEnabled: true,
            cycleCount: 137,
            timeRemainingMinutes: -1,
            maxCapacityPercent: 105
        )
        XCTAssertEqual(laptop.chargeFraction ?? -1, 1.0, accuracy: 0.0001)
        XCTAssertNil(laptop.timeRemainingMinutes)
        XCTAssertNil(laptop.maxCapacityPercent)

        let healthSample = BatteryReading(
            hasInternalBattery: true,
            chargeFraction: 0.80,
            chargingState: .onHold,
            powerSource: .acPower,
            designCapacityMah: 4563,
            rawMaxCapacityMah: 4496,
            temperatureCelsius: 31.2,
            batteryWatts: 0.0,
            systemPowerInWatts: 4.93,
            systemLoadWatts: 4.93
        )
        XCTAssertEqual(healthSample.healthPercent ?? 0, 98.53, accuracy: 0.1)
        XCTAssertEqual(OrbitFormat.temperature(healthSample.temperatureCelsius), "31.2 °C")
        XCTAssertEqual(OrbitFormat.temperature(nil), "Unavailable")
        XCTAssertEqual(OrbitFormat.watts(healthSample.batteryWatts, signed: true), "0.0 W")
        XCTAssertEqual(OrbitFormat.watts(18.4, signed: true), "+18.4 W")
        XCTAssertEqual(OrbitFormat.watts(-8.2, signed: true), "−8.2 W")
        XCTAssertEqual(BatteryReading.signedWatts(fromRawMilliwatts: 0), 0.0)
        let neg = UInt64(bitPattern: Int64(-10_500))
        XCTAssertEqual(BatteryReading.signedWatts(fromRawMilliwatts: neg) ?? 0, -10.5, accuracy: 0.01)

        let thermals = ThermalReading(cpuTemperatureCelsius: 47.3, gpuTemperatureCelsius: -5, batteryTemperatureCelsius: 31.2, nandTemperatureCelsius: 250)
        XCTAssertEqual(thermals.cpuTemperatureCelsius, 47.3)
        XCTAssertNil(thermals.gpuTemperatureCelsius)
        XCTAssertEqual(thermals.batteryTemperatureCelsius, 31.2)
        XCTAssertNil(thermals.nandTemperatureCelsius)
    }

    func testDiskVolumeCalculations() {
        let vol = DiskVolumeSnapshot(
            volumeName: "Macintosh HD",
            mountPath: "/",
            totalBytes: 500_000_000_000,
            availableBytes: 200_000_000_000,
            importantAvailableBytes: 220_000_000_000
        )
        XCTAssertEqual(vol.usedBytes, 300_000_000_000)
        XCTAssertEqual(vol.utilization, 0.6, accuracy: 0.0001)
        XCTAssertEqual(DiskVolumeSnapshot.empty.utilization, 0)
    }

    func testDiskCleanupValidatorBlocksCriticalAndTraversalPaths() {
        let roots = DiskCleanupValidator.defaultAllowedRoots(
            homePath: "/Users/tester",
            tempPath: "/var/folders/tmp"
        )

        // Safe user-owned items inside allowed roots
        XCTAssertTrue(DiskCleanupValidator.isSafeToTrash(path: "/Users/tester/Downloads/archive.zip", allowedRoots: roots))
        XCTAssertTrue(DiskCleanupValidator.isSafeToTrash(path: "/Users/tester/Library/Caches/com.example/cache.bin", allowedRoots: roots))
        XCTAssertTrue(DiskCleanupValidator.isSafeToTrash(path: "/var/folders/tmp/scratch.tmp", allowedRoots: roots))

        // Forbidden: root, system dirs, traversal, roots themselves, apps
        XCTAssertFalse(DiskCleanupValidator.isSafeToTrash(path: "/", allowedRoots: roots))
        XCTAssertFalse(DiskCleanupValidator.isSafeToTrash(path: "/System/Library/CoreServices", allowedRoots: roots))
        XCTAssertFalse(DiskCleanupValidator.isSafeToTrash(path: "/Library/Preferences/foo.plist", allowedRoots: roots))
        XCTAssertFalse(DiskCleanupValidator.isSafeToTrash(path: "/usr/bin/env", allowedRoots: roots))
        XCTAssertFalse(DiskCleanupValidator.isSafeToTrash(path: "/Applications/Safari.app", allowedRoots: roots))
        XCTAssertFalse(DiskCleanupValidator.isSafeToTrash(path: "/Users/tester/Downloads", allowedRoots: roots))
        XCTAssertFalse(DiskCleanupValidator.isSafeToTrash(path: "/Users/tester/Downloads/../../System/foo", allowedRoots: roots))
        XCTAssertFalse(DiskCleanupValidator.isSafeToTrash(path: "relative/path.txt", allowedRoots: roots))
    }

    func testFormatHelpersForNetworkBatteryAndStorage() {
        XCTAssertEqual(OrbitFormat.compactRate(500), "500B")
        XCTAssertEqual(OrbitFormat.compactRate(24_000), "24K")
        XCTAssertEqual(OrbitFormat.compactRate(2_500_000), "2.5M")
        XCTAssertEqual(OrbitFormat.minutesDuration(125), "2h 5m")
        XCTAssertEqual(OrbitFormat.minutesDuration(42), "42m")
        XCTAssertEqual(OrbitFormat.countdown(3665), "1:01:05")
        XCTAssertEqual(OrbitFormat.countdown(95), "01:35")
    }

    func testSQLitePersistsNetworkAndDiskColumns() async {
        let store = MetricsHistoryStore(inMemory: true, retentionPolicy: .oneHour)
        let snapshot = SystemSnapshot(
            capturedAt: .now,
            cpu: CPUReading(total: 0.25, user: 0.15, system: 0.10, idle: 0.75),
            memory: MemoryReading(
                physicalBytes: 16_000_000_000,
                activeBytes: 4_000_000_000,
                inactiveBytes: 2_000_000_000,
                wiredBytes: 2_000_000_000,
                compressedBytes: 1_000_000_000,
                availableBytes: 5_000_000_000,
                swapUsedBytes: 0,
                pressure: .normal
            ),
            gpu: GPUReading(name: "Apple M2", utilization: 0.22),
            network: NetworkReading(
                connectionState: .connected,
                primaryInterface: "en0",
                primaryKind: .wifi,
                downloadBytesPerSecond: 123_456,
                uploadBytesPerSecond: 45_678,
                isWarm: true
            ),
            diskVolume: DiskVolumeSnapshot(
                volumeName: "Macintosh HD",
                mountPath: "/",
                totalBytes: 500_000_000_000,
                availableBytes: 200_000_000_000,
                importantAvailableBytes: 210_000_000_000
            ),
            isWarm: true
        )

        await store.append(HistorySample(snapshot: snapshot))
        let rows = await store.query(range: .fiveMinutes, now: .now.addingTimeInterval(1))
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?.networkDownBps ?? -1, 123_456, accuracy: 0.1)
        XCTAssertEqual(rows.first?.networkUpBps ?? -1, 45_678, accuracy: 0.1)
        XCTAssertEqual(rows.first?.diskUsedBytes, 300_000_000_000)
    }
}
