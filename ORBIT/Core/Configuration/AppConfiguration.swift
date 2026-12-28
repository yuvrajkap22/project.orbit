import SwiftUI

public enum NavigationSection: String, CaseIterable, Identifiable, Sendable {
    case overview = "Overview"
    case systemMonitor = "System Monitor"
    case altTab = "⌥ Tab"
    case clipboard = "Clipboard"
    case storage = "Storage"
    case battery = "Battery & Power"
    case network = "Network"
    case settings = "Settings"

    public var id: String { rawValue }
    public var icon: String {
        switch self {
        case .overview: "circle.grid.2x2"
        case .systemMonitor: "waveform.path.ecg"
        case .altTab: "arrow.left.arrow.right"
        case .clipboard: "doc.on.clipboard"
        case .storage: "internaldrive"
        case .battery: "battery.75percent"
        case .network: "antenna.radiowaves.left.and.right"
        case .settings: "gearshape"
        }
    }

    public var summary: String {
        switch self {
        case .overview: "Live snapshot of CPU, memory, swap, and active apps."
        case .systemMonitor: "Detailed processor, memory composition, and history."
        case .altTab: "Configure ⌥ Tab switching, layout previews, and window snapping."
        case .clipboard: "Local-only clipboard history with privacy controls."
        case .storage: "Categorized disk usage and safe cleanup workflows."
        case .battery: "Power source, battery health, and keep-awake controls."
        case .network: "Live throughput, interfaces, and traffic trends."
        case .settings: "Appearance, monitoring, permissions, and license."
        }
    }
}

public enum SwitcherMode: String, CaseIterable, Identifiable, Sendable {
    case applications = "Applications"
    case windows = "Windows"
    public var id: String { rawValue }
}

public enum OrbitAppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    public var id: String { rawValue }

    public var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    public static func from(storedValue: String?) -> OrbitAppearanceMode {
        guard let storedValue, let mode = OrbitAppearanceMode(rawValue: storedValue) else {
            return .system
        }
        return mode
    }
}

public enum OrbitMotionPreference: String, CaseIterable, Identifiable, Sendable {
    case system = "System"
    case reduced = "Reduced"
    public var id: String { rawValue }

    public static func from(storedValue: String?) -> OrbitMotionPreference {
        guard let storedValue, let pref = OrbitMotionPreference(rawValue: storedValue) else {
            return .system
        }
        return pref
    }
}

public enum OrbitAnimationSpeed: String, CaseIterable, Identifiable, Sendable {
    case fast = "Fast"
    case regular = "Regular"
    case off = "Off"

    public var id: String { rawValue }

    public var durationScale: Double {
        switch self {
        case .fast: 0.65
        case .regular: 1.0
        case .off: 0.0
        }
    }

    public static func from(storedValue: String?) -> OrbitAnimationSpeed {
        guard let storedValue, let speed = OrbitAnimationSpeed(rawValue: storedValue) else {
            return .regular
        }
        return speed
    }
}
