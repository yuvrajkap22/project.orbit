import Foundation

public enum LicenseVerificationResult: Equatable, Sendable {
    case verified(LicenseState)
    case notConfigured
    case failed(String)
}

/// Provider-neutral licensing boundary. Future StoreKit / Sparkle / Paddle / Stripe
/// implementations can conform here without modifying feature views or core monitoring.
public protocol LicenseVerifying: Sendable {
    func verifyStoredLicense() async -> LicenseVerificationResult
    func restorePurchases() async -> LicenseVerificationResult
}

/// Default offline implementation used before a commercial licensing provider is connected.
/// Performs zero network calls and invents no accounts, prices, or payment endpoints.
public struct LocalOnlyLicenseVerifier: LicenseVerifying {
    public init() {}

    public func verifyStoredLicense() async -> LicenseVerificationResult {
        .notConfigured
    }

    public func restorePurchases() async -> LicenseVerificationResult {
        .notConfigured
    }
}

public extension OrbitFeature {
    var displayName: String {
        switch self {
        case .basicMonitoring: "Basic system monitoring"
        case .advancedMonitoring: "Advanced system monitoring"
        case .menuBarWidgets: "Menu-bar widgets"
        case .historicalAnalytics: "Historical analytics"
        case .advancedProcessInsights: "Advanced process insights"
        case .applicationSwitching: "Application switching"
        case .windowSwitching: "Individual window switching"
        case .basicSnapping: "Basic window snapping"
        case .customLayouts: "Custom window layouts"
        case .clipboardHistory: "Basic clipboard history"
        case .advancedClipboard: "Advanced clipboard management"
        case .networkMonitoring: "Network monitoring"
        case .networkHistory: "Network history"
        case .batteryAnalytics: "Battery & power analytics"
        case .basicStorage: "Basic storage info"
        case .advancedStorage: "Advanced disk analysis"
        case .extendedCustomization: "Extended customization"
        }
    }
}
