import Foundation

/// A provider-neutral entitlement boundary. Payment and license verification can plug in here later
/// without introducing accounts, cloud dependencies, or hardcoded prices into feature views.
public enum OrbitFeature: String, CaseIterable, Sendable {
    case basicMonitoring
    case advancedMonitoring
    case menuBarWidgets
    case historicalAnalytics
    case advancedProcessInsights
    case applicationSwitching
    case windowSwitching
    case basicSnapping
    case customLayouts
    case clipboardHistory
    case advancedClipboard
    case networkMonitoring
    case networkHistory
    case batteryAnalytics
    case basicStorage
    case advancedStorage
    case extendedCustomization
}

public enum EntitlementTier: String, Codable, Sendable {
    case free
    case pro
}

public enum LicenseState: Equatable, Sendable {
    case free
    case proActive(expiresAt: Date?)
    case proExpired(expiredAt: Date)

    public var effectiveTier: EntitlementTier {
        switch self {
        case .free, .proExpired: .free
        case .proActive: .pro
        }
    }
}

public protocol EntitlementProviding: Sendable {
    var licenseState: LicenseState { get }
    func isAvailable(_ feature: OrbitFeature) -> Bool
}

public struct FeatureRegistry: EntitlementProviding, Sendable {
    public static let defaultMatrix: [OrbitFeature: EntitlementTier] = [
        .basicMonitoring: .free,
        .menuBarWidgets: .free,
        .applicationSwitching: .free,
        .windowSwitching: .free,
        .basicSnapping: .free,
        .clipboardHistory: .free,
        .networkMonitoring: .free,
        .batteryAnalytics: .free,
        .basicStorage: .free,
        .advancedMonitoring: .pro,
        .historicalAnalytics: .pro,
        .advancedProcessInsights: .pro,
        .customLayouts: .pro,
        .advancedClipboard: .pro,
        .networkHistory: .pro,
        .advancedStorage: .pro,
        .extendedCustomization: .pro
    ]

    public let licenseState: LicenseState
    public let matrix: [OrbitFeature: EntitlementTier]

    public var tier: EntitlementTier { licenseState.effectiveTier }

    public init(
        tier: EntitlementTier = .free,
        matrix: [OrbitFeature: EntitlementTier] = Self.defaultMatrix
    ) {
        self.licenseState = tier == .pro ? .proActive(expiresAt: nil) : .free
        self.matrix = matrix
    }

    public init(
        licenseState: LicenseState,
        matrix: [OrbitFeature: EntitlementTier] = Self.defaultMatrix
    ) {
        self.licenseState = licenseState
        self.matrix = matrix
    }

    public func isAvailable(_ feature: OrbitFeature) -> Bool {
        tier == .pro || matrix[feature, default: .pro] == .free
    }
}
