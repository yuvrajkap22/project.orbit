import XCTest
@testable import OrbitCore

final class OrbitMilestone2Tests: XCTestCase {
    func testMetricHistoryBufferIgnoresColdSnapshotsAndEnforcesCapacity() {
        var buffer = MetricHistoryBuffer(capacity: 3)
        let cold = SystemSnapshot(capturedAt: .now, cpu: .empty, memory: .empty, isWarm: false)
        buffer.append(snapshot: cold)
        XCTAssertTrue(buffer.points.isEmpty)

        for step in 1...5 {
            let warm = SystemSnapshot(
                capturedAt: Date(timeIntervalSince1970: Double(step)),
                cpu: CPUReading(total: Double(step) * 0.1, user: 0.1, system: 0.1, idle: 0.8),
                memory: MemoryReading(physicalBytes: 100, activeBytes: UInt64(step * 10), inactiveBytes: 0, wiredBytes: 0, compressedBytes: 0, availableBytes: 50, swapUsedBytes: 0),
                isWarm: true
            )
            buffer.append(snapshot: warm)
        }

        XCTAssertEqual(buffer.points.count, 3)
        XCTAssertEqual(buffer.points.first?.cpuTotal ?? 0, 0.3, accuracy: 0.0001)
        XCTAssertEqual(buffer.points.last?.cpuTotal ?? 0, 0.5, accuracy: 0.0001)

        buffer.reset()
        XCTAssertTrue(buffer.points.isEmpty)
    }

    func testAppearanceAndMotionPreferenceParsing() {
        XCTAssertEqual(OrbitAppearanceMode.from(storedValue: "Light"), .light)
        XCTAssertEqual(OrbitAppearanceMode.from(storedValue: "Dark"), .dark)
        XCTAssertEqual(OrbitAppearanceMode.from(storedValue: "System"), .system)
        XCTAssertEqual(OrbitAppearanceMode.from(storedValue: "Invalid"), .system)
        XCTAssertNil(OrbitAppearanceMode.system.preferredColorScheme)
        XCTAssertNotNil(OrbitAppearanceMode.light.preferredColorScheme)
        XCTAssertNotNil(OrbitAppearanceMode.dark.preferredColorScheme)

        XCTAssertEqual(OrbitMotionPreference.from(storedValue: "Reduced"), .reduced)
        XCTAssertEqual(OrbitMotionPreference.from(storedValue: "unknown"), .system)
    }

    func testFeatureMatrixCoversEveryDefinedFeature() {
        let missing = OrbitFeature.allCases.filter { FeatureRegistry.defaultMatrix[$0] == nil }
        XCTAssertTrue(missing.isEmpty, "Missing matrix entries: \(missing)")
    }

    func testNavigationSectionsMatchCurrentSpec() {
        // Overview, System Monitor, ⌥ Tab, Clipboard, Storage, Battery & Power, Network, Settings.
        XCTAssertEqual(NavigationSection.allCases.count, 8)
        for section in NavigationSection.allCases {
            XCTAssertFalse(section.icon.isEmpty)
            XCTAssertFalse(section.summary.isEmpty)
        }
    }
}
