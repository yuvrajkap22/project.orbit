import Foundation

/// Shared numeric and byte formatting helpers for consistent display across views and menu bar.
public enum OrbitFormat {
    public static func percent(_ fraction: Double, decimals: Int = 0) -> String {
        let clamped = min(max(fraction.isFinite ? fraction : 0, 0), 1)
        return String(format: "%.\(max(0, decimals))f%%", clamped * 100)
    }

    public static func memoryBytes(_ bytes: UInt64) -> String {
        if bytes == 0 { return "0 KB" }
        return ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .memory)
    }

    /// Decimal (base-10) storage formatting matching macOS Finder & Storage Settings.
    public static func diskBytes(_ bytes: UInt64) -> String {
        if bytes == 0 { return "0 KB" }
        return ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .file)
    }

    public static func byteRate(_ bytesPerSecond: Double) -> String {
        let safe = max(0, bytesPerSecond.isFinite ? bytesPerSecond : 0)
        return "\(ByteCountFormatter.string(fromByteCount: Int64(clamping: Int64(safe)), countStyle: .file))/s"
    }

    public static func compactRate(_ bytesPerSecond: Double) -> String {
        let safe = max(0, bytesPerSecond.isFinite ? bytesPerSecond : 0)
        if safe >= 1_000_000_000 { return String(format: "%.1fG", safe / 1_000_000_000) }
        if safe >= 1_000_000 { return String(format: "%.1fM", safe / 1_000_000) }
        if safe >= 1_000 { return String(format: "%.0fK", safe / 1_000) }
        return String(format: "%.0fB", safe)
    }

    public static func minutesDuration(_ minutes: Int) -> String {
        let clamped = max(0, minutes)
        let hours = clamped / 60
        let mins = clamped % 60
        if hours > 0 { return "\(hours)h \(mins)m" }
        return "\(mins)m"
    }

    public static func countdown(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }

    public static func intervalLabel(_ seconds: Double) -> String {
        if seconds == 1 { return "1 second" }
        return String(format: "%.0f seconds", seconds)
    }

    public static func count(_ value: Int, singular: String, plural: String? = nil) -> String {
        let word = value == 1 ? singular : (plural ?? "\(singular)s")
        return "\(value) \(word)"
    }

    public static func temperature(_ celsius: Double?) -> String {
        guard let celsius, celsius.isFinite, celsius > 0, celsius < 130 else {
            return "Unavailable"
        }
        return String(format: "%.1f °C", celsius)
    }

    public static func watts(_ value: Double?, signed: Bool = false) -> String {
        guard let value, value.isFinite else { return "Unavailable" }
        if signed {
            if abs(value) < 0.05 { return "0.0 W" }
            return value > 0 ? String(format: "+%.1f W", value) : String(format: "−%.1f W", abs(value))
        }
        return String(format: "%.1f W", max(0, value))
    }

    public static func uptime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let mins = (total % 3_600) / 60
        if days > 0 {
            return "\(count(days, singular: "day")), \(count(hours, singular: "hour"))"
        }
        if hours > 0 {
            return "\(count(hours, singular: "hour")), \(count(mins, singular: "min"))"
        }
        return count(mins, singular: "min")
    }
}
