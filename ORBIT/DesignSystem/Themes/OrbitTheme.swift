import SwiftUI
import OrbitCore

/// Single shared animation resolver respecting macOS Reduce Motion,
/// the in-app motion preference, and the Fast / Regular / Off speed setting.
enum OrbitMotion {
    enum Kind {
        case quick
        case transition
        case switcherGlide
    }

    static func resolve(
        systemReduceMotion: Bool,
        preferenceRaw: String = OrbitMotionPreference.system.rawValue,
        speedRaw: String = OrbitAnimationSpeed.regular.rawValue,
        kind: Kind = .quick
    ) -> Animation? {
        let speedScale = OrbitAnimationSpeed.from(storedValue: speedRaw).durationScale
        let reduced = systemReduceMotion
            || OrbitMotionPreference.from(storedValue: preferenceRaw) == .reduced
            || speedScale == 0
        guard !reduced else { return nil }
        let baseDuration: Double = switch kind {
        case .quick, .switcherGlide: 0.15
        case .transition: 0.24
        }
        return .timingCurve(0.22, 1, 0.36, 1, duration: max(0.08, baseDuration * speedScale))
    }
}

/// Unified design-system namespace combining spacing, radii, shadows, animations, and
/// convenience accessors that keep existing call sites clean and consistent.
enum OrbitTheme {
    // Legacy-compatible convenient brand colors (adaptive views should prefer OrbitColors.*(_ scheme)).
    static let accent = OrbitColors.brandTeal
    static let signal = OrbitColors.brandBlue
    static let warning = OrbitColors.brandAmber
    static let danger = Color(red: 0.851, green: 0.263, blue: 0.263) // #D94343

    enum Spacing {
        static let hairline: CGFloat = 4
        static let micro: CGFloat = 4
        static let compact: CGFloat = 8
        static let tight: CGFloat = 12
        static let standard: CGFloat = 16
        static let comfortable: CGFloat = 24
        static let generous: CGFloat = 24
        static let page: CGFloat = 24
    }

    enum Icon {
        /// Fixed container width for inline SF Symbols so text baselines align vertically.
        static let inlineSlot: CGFloat = 18
        /// Fixed container width for sidebar navigation SF Symbols.
        static let sidebarSlot: CGFloat = 20
        /// Gap between an inline icon and its adjacent label inside rows.
        static let rowGap: CGFloat = 10
        /// Gap between an icon and its label inside compact buttons and pills.
        static let labelGap: CGFloat = 6
        /// Gap between an icon and text inside tight chips / telemetry cells.
        static let compactGap: CGFloat = 4
    }

    enum Radius {
        static let chip: CGFloat = 8
        static let button: CGFloat = 12
        static let small: CGFloat = 12
        static let control: CGFloat = 16
        static let medium: CGFloat = 24
        static let large: CGFloat = 24
        static let window: CGFloat = 28
    }

    enum Shadow {
        static func cardColor(_ scheme: ColorScheme, reducedTransparency: Bool) -> Color {
            .clear
        }

        static func cardRadius(_ scheme: ColorScheme) -> CGFloat { 0 }

        static func cardYOffset(_ scheme: ColorScheme) -> CGFloat { 0 }
    }

    enum Motion {
        /// Orbit Bento micro-interaction curve (`cubic-bezier(0.22, 1, 0.36, 1)`, 150ms).
        static let quick = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.15)
        /// Orbit Bento modal/step transition curve (`cubic-bezier(0.22, 1, 0.36, 1)`, 240ms).
        static let transition = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.24)
        /// Crisp critically damped glide for the keyboard switcher highlight (zero bounce, 150ms response).
        static let switcherGlide = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.15)
        static let smooth = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.24)
    }

    static func surface(_ scheme: ColorScheme) -> Color { OrbitColors.windowCanvas(scheme) }
    static func card(_ scheme: ColorScheme) -> Color { OrbitColors.cardSurface(scheme) }
    static func elevatedCard(_ scheme: ColorScheme) -> Color { OrbitColors.elevatedCardSurface(scheme) }
    static func hairline(_ scheme: ColorScheme) -> Color { OrbitColors.hairline(scheme) }
}
