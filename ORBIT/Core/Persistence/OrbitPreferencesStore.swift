import Foundation

/// Centralized persistence keys for user preferences stored locally in UserDefaults.
public enum OrbitPreferenceKey {
    public static let appearance = "appearance"
    public static let motionPreference = "motionPreference"
    public static let animationSpeed = "animationSpeed"
    public static let monitoringInterval = "monitoringInterval"
    public static let showCPUWidget = "showCPUWidget"
    public static let showMemoryWidget = "showMemoryWidget"
    public static let menuBarConfiguration = "menuBarConfiguration"
    public static let historyRetention = "historyRetention"
    public static let historyRange = "historyRange"
    public static let defaultSwitcherMode = "defaultSwitcherMode"
    public static let windowSwitcherConfiguration = "windowSwitcherConfiguration"
    public static let windowManagementConfiguration = "windowManagementConfiguration"
    public static let clipboardConfiguration = "clipboardConfiguration"
    public static let featureNetworkEnabled = "featureNetworkEnabled"
    public static let featureBatteryEnabled = "featureBatteryEnabled"
    public static let featureStorageEnabled = "featureStorageEnabled"
    public static let showInDock = "showInDock"
    public static let hasCompletedOnboarding = "hasCompletedOnboarding"
    public static let lastLaunchedAppVersion = "lastLaunchedAppVersion"
    public static let updateFeedURL = "updateFeedURL"
    public static let autoCheckUpdates = "autoCheckUpdates"
}

/// Abstract local key-value store boundary so modules do not couple directly to UserDefaults.
public protocol OrbitPreferencesStore: Sendable {
    func string(forKey key: String) -> String?
    func double(forKey key: String) -> Double?
    func bool(forKey key: String) -> Bool?
    func set(_ value: String, forKey key: String)
    func set(_ value: Double, forKey key: String)
    func set(_ value: Bool, forKey key: String)
}

public final class UserDefaultsPreferencesStore: OrbitPreferencesStore, @unchecked Sendable {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func string(forKey key: String) -> String? {
        defaults.string(forKey: key)
    }

    public func double(forKey key: String) -> Double? {
        defaults.object(forKey: key) == nil ? nil : defaults.double(forKey: key)
    }

    public func bool(forKey key: String) -> Bool? {
        defaults.object(forKey: key) == nil ? nil : defaults.bool(forKey: key)
    }

    public func set(_ value: String, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    public func set(_ value: Double, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    public func set(_ value: Bool, forKey key: String) {
        defaults.set(value, forKey: key)
    }
}
