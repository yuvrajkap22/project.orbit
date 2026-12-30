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

    // MARK: - Phase 1 (v1.1.8) Window Management Geometry, Strict Matching & Hotkeys

    func testAXAndAppKitCoordinateRoundTrip() {
        let primaryHeight: CGFloat = 900
        let original = CGRect(x: -1200, y: 120, width: 800, height: 600)
        let ax = WindowSnapMath.appKitToAX(rect: original, primaryScreenHeight: primaryHeight)
        let roundTripped = WindowSnapMath.axToAppKit(rect: ax, primaryScreenHeight: primaryHeight)
        XCTAssertEqual(roundTripped, original)
    }

    func testBestScreenIndexHandlesMultiMonitorAndEdgeStraddling() {
        let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let secondaryLeft = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let screens = [primary, secondaryLeft]

        let onPrimary = CGRect(x: 100, y: 100, width: 800, height: 600)
        XCTAssertEqual(WindowSnapMath.bestScreenIndex(forAppKitRect: onPrimary, screenFrames: screens), 0)

        let straddlingMostlyLeft = CGRect(x: -600, y: 100, width: 800, height: 600) // 600px on left, 200px on primary
        XCTAssertEqual(WindowSnapMath.bestScreenIndex(forAppKitRect: straddlingMostlyLeft, screenFrames: screens), 1)

        let offAllScreens = CGRect(x: 5000, y: 5000, width: 400, height: 300)
        XCTAssertNil(WindowSnapMath.bestScreenIndex(forAppKitRect: offAllScreens, screenFrames: screens))
    }

    func testMatchWindowIndexNeverFallsBackToFirstWindow() {
        let titles: [String?] = ["Document A", "Settings"]
        let bounds: [CGRect?] = [
            CGRect(x: 0, y: 40, width: 700, height: 600),
            CGRect(x: 900, y: 100, width: 400, height: 500)
        ]

        // Distinct title match wins.
        let exact = WindowSnapMath.matchWindowIndex(
            targetTitle: "Settings",
            hasDistinctTitle: true,
            targetBounds: CGRect(x: 0, y: 40, width: 700, height: 600),
            candidateTitles: titles,
            candidateBounds: bounds
        )
        XCTAssertEqual(exact, 1)

        // Close bounds match when title is unavailable.
        let byBounds = WindowSnapMath.matchWindowIndex(
            targetTitle: "",
            hasDistinctTitle: false,
            targetBounds: CGRect(x: 904, y: 102, width: 400, height: 500),
            candidateTitles: titles,
            candidateBounds: bounds
        )
        XCTAssertEqual(byBounds, 1)

        // Far-off mismatch MUST return nil (never index 0).
        let mismatch = WindowSnapMath.matchWindowIndex(
            targetTitle: "Missing Window",
            hasDistinctTitle: true,
            targetBounds: CGRect(x: 2000, y: 2000, width: 300, height: 200),
            candidateTitles: titles,
            candidateBounds: bounds
        )
        XCTAssertNil(mismatch)
    }

    func testWindowsOnScreenFiltersToTargetDisplayAndExcludesOrbit() {
        let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let secondaryRight = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
        let screens = [primary, secondaryRight]
        let selfPID: Int32 = 999

        let descriptors = [
            SwitchableWindowDescriptor(id: 1, pid: 10, appName: "Safari", bundleIdentifier: nil, rawTitle: "A", bounds: CGRect(x: 100, y: 100, width: 700, height: 500), isOnScreen: true, zOrderIndex: 0, appLastActiveRank: 0),
            SwitchableWindowDescriptor(id: 2, pid: 20, appName: "Notes", bundleIdentifier: nil, rawTitle: "B", bounds: CGRect(x: 1600, y: 100, width: 700, height: 500), isOnScreen: true, zOrderIndex: 1, appLastActiveRank: 1),
            SwitchableWindowDescriptor(id: 3, pid: selfPID, appName: "Orbit", bundleIdentifier: nil, rawTitle: "Orbit", bounds: CGRect(x: 120, y: 120, width: 900, height: 600), isOnScreen: true, zOrderIndex: 2, appLastActiveRank: 2)
        ]

        let onPrimary = WindowSnapMath.windowsOnScreen(descriptors: descriptors, targetScreenIndex: 0, screenFrames: screens, primaryScreenHeight: 900, selfPID: selfPID)
        XCTAssertEqual(onPrimary, [0])

        let onSecondary = WindowSnapMath.windowsOnScreen(descriptors: descriptors, targetScreenIndex: 1, screenFrames: screens, primaryScreenHeight: 900, selfPID: selfPID)
        XCTAssertEqual(onSecondary, [1])
    }

    func testWindowManagementConfigMigratesLegacyJSONAndDetectsHotkeyConflicts() {
        let legacyJSON = #"{"enabled":true,"windowGapPoints":12,"customLayouts":[]}"#
        let migrated = WindowManagementConfiguration.decoded(from: legacyJSON)
        XCTAssertTrue(migrated.enabled)
        XCTAssertTrue(migrated.hotkeysEnabled)
        XCTAssertEqual(migrated.windowGapPoints, 12)
        XCTAssertEqual(migrated.binding(for: .leftHalf)?.displayName, "⌃ ⌥ ←")
        XCTAssertEqual(migrated.binding(for: .maximize)?.displayName, "⌃ ⌥ ↩")

        var cfg = migrated
        let leftBinding = cfg.binding(for: .leftHalf)!
        cfg.setBinding(leftBinding, for: .center)
        XCTAssertEqual(cfg.conflictingActions(for: leftBinding, excluding: .center), [.leftHalf])

        let switcherClash = WindowSnapHotkeyBinding(keyCode: SwitcherHotkeyPreset.optionTab.keyCode, carbonModifiers: SwitcherHotkeyPreset.optionTab.carbonModifiers, displayName: "⌥ Tab")
        XCTAssertTrue(switcherClash.conflicts(with: .optionTab))
        XCTAssertFalse(leftBinding.conflicts(with: .optionTab))
    }
}
