import XCTest
import CoreGraphics
@testable import OrbitCore

final class OrbitMilestone6Tests: XCTestCase {
    func testWindowSnapMathStaysInsideVisibleFrame() {
        let visible = CGRect(x: 0, y: 25, width: 1440, height: 875)
        let left = WindowSnapMath.frame(for: .leftHalf, in: visible, gap: 8)
        let right = WindowSnapMath.frame(for: .rightHalf, in: visible, gap: 8)

        XCTAssertEqual(left.minX, 8)
        XCTAssertEqual(right.maxX, 1432)
        XCTAssertLessThan(left.maxX, right.minX)
        XCTAssertGreaterThanOrEqual(left.minY, visible.minY)
        XCTAssertLessThanOrEqual(left.maxY, visible.maxY)
    }

    func testAppKitToAXCoordinateConversion() {
        let appKitRect = CGRect(x: 100, y: 200, width: 600, height: 400)
        let ax = WindowSnapMath.appKitToAX(rect: appKitRect, primaryScreenHeight: 900)
        XCTAssertEqual(ax.origin.x, 100)
        XCTAssertEqual(ax.origin.y, 300) // 900 - (200 + 400)
        XCTAssertEqual(ax.width, 600)
        XCTAssertEqual(ax.height, 400)
    }

    func testWindowManagementConfigurationRoundTripAndCRUD() {
        var cfg = WindowManagementConfiguration.default
        cfg.enabled = false
        cfg.windowGapPoints = 12
        cfg.addCustomLayout(name: "Coding", zones: [
            LayoutZone(name: "Editor", x: 0, y: 0, width: 0.7, height: 1),
            LayoutZone(name: "Terminal", x: 0.7, y: 0, width: 0.3, height: 1)
        ])
        XCTAssertEqual(cfg.customLayouts.count, 1)
        let id = cfg.customLayouts[0].id
        cfg.renameCustomLayout(id: id, newName: "Dev Split")
        let encoded = cfg.encodedString()
        let decoded = WindowManagementConfiguration.decoded(from: encoded)
        XCTAssertEqual(decoded.enabled, false)
        XCTAssertEqual(decoded.windowGapPoints, 12)
        XCTAssertEqual(decoded.customLayouts.first?.name, "Dev Split")

        var mutable = decoded
        mutable.deleteCustomLayout(id: id)
        XCTAssertTrue(mutable.customLayouts.isEmpty)
        XCTAssertEqual(mutable.allLayouts.count, 4) // built-ins remain intact
    }

    func testEnergyImpactWeightsWakeupsAndIO() {
        let idle = ProcessCPUMath.energyImpact(cpuPercent: 0, idleWakeupsPerSecond: 0, interruptWakeupsPerSecond: 0, diskBytesPerSecond: 0)
        XCTAssertEqual(idle, 0)

        let wakeupHeavy = ProcessCPUMath.energyImpact(cpuPercent: 2.0, idleWakeupsPerSecond: 100, interruptWakeupsPerSecond: 40, diskBytesPerSecond: 0)
        let cpuOnly = ProcessCPUMath.energyImpact(cpuPercent: 2.0, idleWakeupsPerSecond: 0, interruptWakeupsPerSecond: 0, diskBytesPerSecond: 0)
        XCTAssertGreaterThan(wakeupHeavy, cpuOnly)

        let ioHeavy = ProcessCPUMath.energyImpact(cpuPercent: 2.0, idleWakeupsPerSecond: 0, interruptWakeupsPerSecond: 0, diskBytesPerSecond: 40_000_000)
        XCTAssertGreaterThan(ioHeavy, cpuOnly)
    }

    func testProcessSortingByEnergyImpact() {
        let lowCPUHighEnergy = ProcessRecord(id: 10, name: "Helper", bundleIdentifier: nil, cpuPercent: 2.0, energyImpact: 55.0, idleWakeupsPerSecond: 90, memoryBytes: 100, threadCount: 2, status: .running, isRegularApp: false, isCurrentProcess: false)
        let highCPULowEnergy = ProcessRecord(id: 20, name: "Batch", bundleIdentifier: nil, cpuPercent: 18.0, energyImpact: 18.0, idleWakeupsPerSecond: 0, memoryBytes: 100, threadCount: 2, status: .running, isRegularApp: false, isCurrentProcess: false)
        let sorted = ProcessCPUMath.sort([highCPULowEnergy, lowCPUHighEnergy], by: .energy, ascending: false)
        XCTAssertEqual(sorted.first?.id, 10)
    }
}
