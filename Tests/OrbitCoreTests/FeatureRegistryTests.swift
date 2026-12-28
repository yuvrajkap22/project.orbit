import XCTest
@testable import OrbitCore

final class FeatureRegistryTests: XCTestCase {
    func testFreeTierKeepsUsefulCoreFeatures() {
        let registry = FeatureRegistry()
        XCTAssertTrue(registry.isAvailable(.basicMonitoring))
        XCTAssertTrue(registry.isAvailable(.applicationSwitching))
        XCTAssertTrue(registry.isAvailable(.windowSwitching))
        XCTAssertTrue(registry.isAvailable(.networkMonitoring))
        XCTAssertTrue(registry.isAvailable(.batteryAnalytics))
        XCTAssertTrue(registry.isAvailable(.basicStorage))
        XCTAssertFalse(registry.isAvailable(.customLayouts))
        XCTAssertFalse(registry.isAvailable(.advancedStorage))
    }

    func testProTierUnlocksAllFeatures() {
        let registry = FeatureRegistry(tier: .pro)
        XCTAssertTrue(OrbitFeature.allCases.allSatisfy(registry.isAvailable))
    }

    func testExpiredLicenseRevertsToFreeTier() {
        let expired = FeatureRegistry(licenseState: .proExpired(expiredAt: Date(timeIntervalSince1970: 1_700_000_000)))
        XCTAssertEqual(expired.tier, .free)
        XCTAssertTrue(expired.isAvailable(.basicMonitoring))
        XCTAssertFalse(expired.isAvailable(.customLayouts))
    }

    func testCustomMatrixOverridesDefaultAllocation() {
        var matrix = FeatureRegistry.defaultMatrix
        matrix[.customLayouts] = .free
        matrix[.clipboardHistory] = .pro
        let registry = FeatureRegistry(tier: .free, matrix: matrix)
        XCTAssertTrue(registry.isAvailable(.customLayouts))
        XCTAssertFalse(registry.isAvailable(.clipboardHistory))
    }
}
