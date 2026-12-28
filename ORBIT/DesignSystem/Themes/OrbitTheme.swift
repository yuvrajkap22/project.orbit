import SwiftUI

/// Unified design-system namespace combining spacing, radii, shadows, animations, and
/// convenience accessors that keep existing call sites clean and consistent.
enum OrbitTheme {
    // Legacy-compatible convenient brand colors (adaptive views should prefer OrbitColors.*(_ scheme)).
    static let accent = OrbitColors.brandTeal
    static let signal = OrbitColors.brandBlue
    static let warning = OrbitColors.brandAmber
    static let danger = Color(red: 0.94, green: 0.32, blue: 0.31)

    enum Spacing {
        static let hairline: CGFloat = 4
        static let micro: CGFloat = 6
        static let compact: CGFloat = 8
        static let tight: CGFloat = 12
        static let standard: CGFloat = 16
        static let comfortable: CGFloat = 20
        static let generous: CGFloat = 24
        static let page: CGFloat = 28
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
        static let medium: CGFloat = 20
        static let large: CGFloat = 24
    }

    enum Shadow {
        static func cardColor(_ scheme: ColorScheme, reducedTransparency: Bool) -> Color {
            guard !reducedTransparency else { return .clear }
            return scheme == .dark
                ? Color.black.opacity(0.24)
                : Color.black.opacity(0.032)
        }

        static func cardRadius(_ scheme: ColorScheme) -> CGFloat {
            scheme == .dark ? 6 : 4
        }

        static func cardYOffset(_ scheme: ColorScheme) -> CGFloat {
            scheme == .dark ? 2 : 1
        }
    }

    enum Motion {
        /// Strong ease-out matching design-system curve tokens (`cubic-bezier(0.23, 1, 0.32, 1)`).
        static let quick = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.12)
        static let transition = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.12)
        /// Crisp critically damped glide for the keyboard switcher highlight (zero bounce, 140ms response).
        static let switcherGlide = Animation.spring(response: 0.14, dampingFraction: 0.90)
        static let smooth = Animation.spring(response: 0.24, dampingFraction: 0.88)
    }

    static func surface(_ scheme: ColorScheme) -> Color { OrbitColors.windowCanvas(scheme) }
    static func card(_ scheme: ColorScheme) -> Color { OrbitColors.cardSurface(scheme) }
    static func elevatedCard(_ scheme: ColorScheme) -> Color { OrbitColors.elevatedCardSurface(scheme) }
    static func hairline(_ scheme: ColorScheme) -> Color { OrbitColors.hairline(scheme) }
}
