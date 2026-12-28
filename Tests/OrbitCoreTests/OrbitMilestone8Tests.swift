import XCTest
@testable import OrbitCore

final class OrbitMilestone8Tests: XCTestCase {
    func testLocalOnlyLicenseVerifierReturnsNotConfigured() async {
        let verifier = LocalOnlyLicenseVerifier()
        let verifyResult = await verifier.verifyStoredLicense()
        let restoreResult = await verifier.restorePurchases()
        XCTAssertEqual(verifyResult, .notConfigured)
        XCTAssertEqual(restoreResult, .notConfigured)
    }

    func testLicenseStateEffectiveTierTransitions() {
        XCTAssertEqual(LicenseState.free.effectiveTier, .free)
        XCTAssertEqual(LicenseState.proActive(expiresAt: nil).effectiveTier, .pro)
        XCTAssertEqual(LicenseState.proExpired(expiredAt: Date(timeIntervalSince1970: 100)).effectiveTier, .free)
    }

    func testAllFeaturesHaveNonEmptyDisplayNames() {
        for feature in OrbitFeature.allCases {
            XCTAssertFalse(feature.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    func testCustomFeatureMatrixOverrideChangesAvailability() {
        var customMatrix = FeatureRegistry.defaultMatrix
        customMatrix[.customLayouts] = .free
        let registry = FeatureRegistry(tier: .free, matrix: customMatrix)
        XCTAssertTrue(registry.isAvailable(.customLayouts))
        XCTAssertFalse(registry.isAvailable(.advancedStorage))
    }
}
