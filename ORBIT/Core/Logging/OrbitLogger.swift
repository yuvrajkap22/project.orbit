import Foundation
import OSLog

/// Unified structured logger for ORBIT. Local-only via Apple's OSLog system; zero telemetry.
public enum OrbitLogger {
    public static let subsystem = Bundle.main.bundleIdentifier ?? "com.orbit.utility"

    public static let app = Logger(subsystem: subsystem, category: "app")
    public static let monitoring = Logger(subsystem: subsystem, category: "monitoring")
    public static let permissions = Logger(subsystem: subsystem, category: "permissions")
    public static let switcher = Logger(subsystem: subsystem, category: "switcher")
    public static let entitlements = Logger(subsystem: subsystem, category: "entitlements")
}
