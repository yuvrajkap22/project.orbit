import SwiftUI

/// Seven canonical whole-number text styles for Orbit.
/// SF Symbol sizing uses `OrbitIconScale` separately.
enum OrbitTypography {
    // MARK: - 7 Canonical Styles (whole-number point sizes only)
    static let display = Font.system(size: 28, weight: .bold, design: .rounded)
    static let title = Font.system(size: 22, weight: .semibold, design: .rounded)
    static let section = Font.system(size: 15, weight: .semibold)
    static let body = Font.system(size: 13, weight: .regular)
    static let caption = Font.system(size: 11, weight: .regular)
    static let metric = Font.system(size: 20, weight: .semibold, design: .rounded)
    static let mono = Font.system(size: 12, weight: .medium, design: .monospaced)

    // MARK: - Weight aliases mapped strictly to the 7 canonical whole-number sizes
    static let pageTitle = title
    static let sectionTitle = section
    static let cardTitle = Font.system(size: 13, weight: .semibold)
    static let metricLarge = display
    static let metricMedium = metric
    static let bodyMedium = Font.system(size: 13, weight: .medium)
    static let subheadline = Font.system(size: 12, weight: .regular)
    static let captionMedium = Font.system(size: 11, weight: .medium)
    static let columnHeader = Font.system(size: 11, weight: .semibold)
    static let eyebrow = Font.system(size: 11, weight: .semibold)
    static let keycap = Font.system(size: 11, weight: .medium, design: .monospaced)
    static let monoValue = mono
}

/// Separate SF Symbol icon scale (whole-number point sizes).
enum OrbitIconScale {
    static let small: CGFloat = 11
    static let regular: CGFloat = 13
    static let medium: CGFloat = 15
    static let large: CGFloat = 18
    static let hero: CGFloat = 24
}
