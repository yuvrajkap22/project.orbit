import SwiftUI

/// Intentionally designed dual-appearance color tokens.
/// Dark mode uses deep graphite and midnight surfaces with luminous teal/blue accents.
/// Light mode uses sophisticated cool-neutral surfaces with deeper, WCAG-conscious accents
/// rather than naive color inversions.
enum OrbitColors {
    // MARK: - Brand & Semantic Accents (Stitch Bento palette, dual-appearance)

    /// Primary electric indigo (`#5842F4` light / `#6F5CF7` dark) for hero CTAs & highlights.
    static func primaryIndigo(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.435, green: 0.361, blue: 0.969) // #6F5CF7
            : Color(red: 0.345, green: 0.259, blue: 0.957) // #5842F4
    }

    static func primaryTint(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.435, green: 0.361, blue: 0.969).opacity(0.18)
            : Color(red: 0.933, green: 0.922, blue: 1.000) // #EEEBFF
    }

    static func periwinkle(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.604, green: 0.651, blue: 0.980) // #9AA6FA
            : Color(red: 0.604, green: 0.651, blue: 0.980) // #9AA6FA
    }

    static func lime(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.824, green: 0.973, blue: 0.396) // #D2F865
            : Color(red: 0.824, green: 0.973, blue: 0.396) // #D2F865
    }

    // MARK: - Consistent Data Series Colors (Light-mode darkened for white backgrounds)

    /// CPU telemetry: luminous lavender in Dark, deeper readable lavender on white in Light.
    static func cpu(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.604, green: 0.651, blue: 0.980) // #9AA6FA
            : Color(red: 0.369, green: 0.392, blue: 0.847) // #5E64D8
    }

    /// RAM telemetry: luminous lime in Dark, deeper readable olive-lime on white in Light.
    static func ram(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.824, green: 0.973, blue: 0.396) // #D2F865
            : Color(red: 0.361, green: 0.490, blue: 0.039) // #5C7D0A
    }

    /// Network download: mint across every screen.
    static func download(_ scheme: ColorScheme) -> Color {
        accent(scheme)
    }

    /// Network upload: blue across every screen.
    static func upload(_ scheme: ColorScheme) -> Color {
        signal(scheme)
    }

    static var onLimeInk: Color {
        Color(red: 0.067, green: 0.075, blue: 0.102) // #11131A
    }

    static func inkPill(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.953, green: 0.961, blue: 0.980) // #F3F5FA
            : Color(red: 0.067, green: 0.075, blue: 0.102) // #11131A
    }

    static func onInkPill(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.067, green: 0.075, blue: 0.102)
            : Color.white
    }

    static func accent(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.220, green: 0.780, blue: 0.590)
            : Color(red: 0.141, green: 0.541, blue: 0.404) // #248A67 mint
    }

    static func emerald(_ scheme: ColorScheme) -> Color {
        accent(scheme)
    }

    static func skyGauge(_ scheme: ColorScheme) -> Color {
        primaryIndigo(scheme)
    }

    static func violet(_ scheme: ColorScheme) -> Color {
        periwinkle(scheme)
    }

    static func signal(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.376, green: 0.580, blue: 0.980)
            : Color(red: 0.231, green: 0.510, blue: 0.965) // #3B82F6 sky
    }

    static func warning(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.945, green: 0.678, blue: 0.247)
            : Color(red: 0.898, green: 0.620, blue: 0.180) // #E59E2E amber
    }

    static func danger(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.925, green: 0.345, blue: 0.345)
            : Color(red: 0.851, green: 0.263, blue: 0.263) // #D94343
    }

    static func memoryWired(_ scheme: ColorScheme) -> Color {
        periwinkle(scheme)
    }

    static func memoryCompressed(_ scheme: ColorScheme) -> Color {
        warning(scheme)
    }

    static func memoryFree(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.11)
            : Color(red: 0.894, green: 0.906, blue: 0.933) // #E4E7EE
    }

    // MARK: - Surfaces (Exact Stitch Bento light palette + dark companion)

    static func windowCanvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.059, green: 0.067, blue: 0.090) // #0F1117
            : Color(red: 0.933, green: 0.941, blue: 0.957) // #EEF0F4
    }

    static func sidebarSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.090, green: 0.102, blue: 0.133) // #171A22
            : Color.white
    }

    static func groupedSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.090, green: 0.102, blue: 0.133) // #171A22
            : Color.white
    }

    static func cardSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.090, green: 0.102, blue: 0.133) // #171A22
            : Color.white
    }

    static func elevatedCardSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.122, green: 0.137, blue: 0.180) // #1F232E
            : Color(red: 0.961, green: 0.965, blue: 0.980) // #F5F6FA
    }

    static func subtleWell(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.122, green: 0.137, blue: 0.180) // #1F232E
            : Color(red: 0.961, green: 0.965, blue: 0.980) // #F5F6FA
    }

    static func surfaceMuted(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.157, green: 0.176, blue: 0.231) // #282D3B
            : Color(red: 0.894, green: 0.906, blue: 0.933) // #E4E7EE
    }

    static func hairline(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.085)
            : Color(red: 0.902, green: 0.910, blue: 0.937) // #E6E8EF
    }

    static func strongHairline(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.15)
            : Color(red: 0.824, green: 0.839, blue: 0.878)
    }

    static func chartGrid(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.065)
            : Color(red: 0.894, green: 0.906, blue: 0.933)
    }

    // MARK: - Ink

    static func primaryInk(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.953, green: 0.961, blue: 0.980) // #F3F5FA
            : Color(red: 0.067, green: 0.075, blue: 0.102) // #11131A
    }

    static func secondaryInk(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.643, green: 0.675, blue: 0.741)
            : Color(red: 0.369, green: 0.392, blue: 0.447) // #5E6472
    }

    static func tertiaryInk(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.600, green: 0.635, blue: 0.706) // #99A2B4 (>= 4.5:1 on #171A22 / #1F232E)
            : Color(red: 0.369, green: 0.392, blue: 0.447) // #5E6472 (>= 4.5:1 on #FFFFFF / #F5F6FA)
    }

    /// Interactive control accent follows Orbit's Stitch indigo.
    static var controlAccent: Color { Color(red: 0.345, green: 0.259, blue: 0.957) } // #5842F4

    static func onAccentInk(_ scheme: ColorScheme) -> Color {
        Color.white
    }

    // MARK: - Static brand palette (official AppIcon / OrbitMark artwork)

    static let brandTeal = Color(red: 0.19, green: 0.78, blue: 0.62)
    static let brandBlue = Color(red: 0.39, green: 0.67, blue: 1.00)
    static let brandAmber = Color(red: 0.96, green: 0.70, blue: 0.32)
    static let brandNavy = Color(red: 0.063, green: 0.082, blue: 0.118)
}
