import XCTest
@testable import OrbitCore

final class OrbitCoreFoundationTests: XCTestCase {
    func testCPUDeltaComputation() {
        let prev = CPUTickCounters(user: 100, system: 50, idle: 300, nice: 10)
        let curr = CPUTickCounters(user: 130, system: 70, idle: 350, nice: 10)
        // Deltas: user=30, system=20, idle=50, nice=0 => total=100
        let reading = CPUReading.fromDeltas(previous: prev, current: curr)
        XCTAssertNotNil(reading)
        XCTAssertEqual(reading!.total, 0.5, accuracy: 0.0001)
        XCTAssertEqual(reading!.user, 0.3, accuracy: 0.0001)
        XCTAssertEqual(reading!.system, 0.2, accuracy: 0.0001)
        XCTAssertEqual(reading!.idle, 0.5, accuracy: 0.0001)
    }

    func testCPUDeltaReturnsNilOnZeroOrCounterRegression() {
        let base = CPUTickCounters(user: 100, system: 50, idle: 300, nice: 10)
        XCTAssertNil(CPUReading.fromDeltas(previous: base, current: base))

        let regressed = CPUTickCounters(user: 99, system: 50, idle: 300, nice: 10)
        XCTAssertNil(CPUReading.fromDeltas(previous: base, current: regressed))
    }

    func testMemoryReadingExcludesInactiveFromUsed() {
        let gig: UInt64 = 1_073_741_824
        let reading = MemoryReading(
            physicalBytes: 16 * gig,
            activeBytes: 4 * gig,
            inactiveBytes: 3 * gig,
            wiredBytes: 2 * gig,
            compressedBytes: 2 * gig,
            availableBytes: 4 * gig,
            swapUsedBytes: 1 * gig
        )
        XCTAssertEqual(reading.usedBytes, 8 * gig)
        XCTAssertEqual(reading.utilization, 0.5, accuracy: 0.0001)
        XCTAssertEqual(reading.freeFraction, 0.25, accuracy: 0.0001)
    }

    func testMemoryReadingMatchesActivityMonitorFormula() {
        let gig: UInt64 = 1_073_741_824
        let reading = MemoryReading(
            physicalBytes: 16 * gig,
            activeBytes: 4 * gig,
            inactiveBytes: 3 * gig,
            internalBytes: 5 * gig,
            externalBytes: 3 * gig,
            wiredBytes: 2 * gig,
            compressedBytes: 5 * gig,
            purgeableBytes: 1 * gig,
            availableBytes: 1 * gig,
            swapUsedBytes: 0
        )
        // App Memory = internal - purgeable = 4 GB; Used = 4 + 2 + 5 = 11 GB; Cached = 3 + 1 = 4 GB
        XCTAssertEqual(reading.appMemoryBytes, 4 * gig)
        XCTAssertEqual(reading.cachedFilesBytes, 4 * gig)
        XCTAssertEqual(reading.usedBytes, 11 * gig)
        XCTAssertEqual(reading.utilization, 11.0 / 16.0, accuracy: 0.0001)
    }

    func testMemoryReadingZeroPhysicalIsSafe() {
        XCTAssertEqual(MemoryReading.empty.utilization, 0)
        XCTAssertEqual(MemoryReading.empty.freeFraction, 0)
    }

    func testOrbitFormatHelpers() {
        XCTAssertEqual(OrbitFormat.percent(0.42), "42%")
        XCTAssertEqual(OrbitFormat.percent(1.5), "100%")
        XCTAssertEqual(OrbitFormat.percent(-0.2), "0%")
        XCTAssertEqual(OrbitFormat.percent(.nan), "0%")
        XCTAssertEqual(OrbitFormat.intervalLabel(1), "1 second")
        XCTAssertEqual(OrbitFormat.intervalLabel(5), "5 seconds")
        XCTAssertEqual(OrbitFormat.count(0, singular: "app"), "0 apps")
        XCTAssertEqual(OrbitFormat.count(1, singular: "app"), "1 app")
        XCTAssertEqual(OrbitFormat.count(4, singular: "app"), "4 apps")
        XCTAssertEqual(OrbitFormat.count(1, singular: "accessible process", plural: "accessible processes"), "1 accessible process")
        XCTAssertEqual(OrbitFormat.count(3, singular: "accessible process", plural: "accessible processes"), "3 accessible processes")
    }

    func testPermissionSnapshotLookup() {
        let snap = OrbitPermissionSnapshot(accessibility: .granted, screenRecording: .notGranted)
        XCTAssertEqual(snap.state(for: .accessibility), .granted)
        XCTAssertTrue(snap.state(for: .accessibility).isGranted)
        XCTAssertEqual(snap.state(for: .screenRecording), .notGranted)
        XCTAssertFalse(snap.state(for: .screenRecording).isGranted)
    }

    func testPreferencesStoreRoundTrip() {
        let suiteName = "com.orbit.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserDefaultsPreferencesStore(defaults: defaults)
        XCTAssertNil(store.string(forKey: OrbitPreferenceKey.appearance))
        store.set("Dark", forKey: OrbitPreferenceKey.appearance)
        store.set(5.0, forKey: OrbitPreferenceKey.monitoringInterval)
        store.set(true, forKey: OrbitPreferenceKey.hasCompletedOnboarding)

        XCTAssertEqual(store.string(forKey: OrbitPreferenceKey.appearance), "Dark")
        XCTAssertEqual(store.double(forKey: OrbitPreferenceKey.monitoringInterval), 5.0)
        XCTAssertEqual(store.bool(forKey: OrbitPreferenceKey.hasCompletedOnboarding), true)
    }
}
