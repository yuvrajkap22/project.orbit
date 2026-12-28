import SwiftUI

/// Consistent native macOS HIG typographic hierarchy on integer optical point sizes.
/// Uses SF Pro for UI chrome/body, SF Rounded for primary headings & hero metrics,
/// and SF Mono strictly for PIDs, shortcuts, and tabular data readouts.
enum OrbitTypography {
    static let display = Font.system(size: 28, weight: .bold, design: .rounded)
    static let pageTitle = Font.system(size: 22, weight: .semibold, design: .rounded)
    static let sectionTitle = Font.system(size: 15, weight: .semibold)
    static let cardTitle = Font.system(size: 13, weight: .semibold)
    static let metricLarge = Font.system(size: 28, weight: .semibold, design: .rounded)
    static let metricMedium = Font.system(size: 20, weight: .semibold, design: .rounded)
    static let body = Font.system(size: 13, weight: .regular)
    static let bodyMedium = Font.system(size: 13, weight: .medium)
    static let subheadline = Font.system(size: 12, weight: .regular)
    static let caption = Font.system(size: 11, weight: .regular)
    static let captionMedium = Font.system(size: 11, weight: .medium)
    static let columnHeader = Font.system(size: 10, weight: .semibold)
    static let eyebrow = Font.system(size: 10, weight: .semibold)
    static let keycap = Font.system(size: 10.5, weight: .medium, design: .monospaced)
    static let monoValue = Font.system(size: 11.5, weight: .medium, design: .monospaced)
}
