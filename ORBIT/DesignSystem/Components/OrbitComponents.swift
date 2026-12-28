import SwiftUI
import OrbitCore

enum OrbitCardVariant {
    case standard
    case elevated
    case subtle
}

struct OrbitCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let variant: OrbitCardVariant
    let padding: CGFloat
    let content: Content

    init(
        variant: OrbitCardVariant = .standard,
        padding: CGFloat = OrbitTheme.Spacing.standard,
        @ViewBuilder content: () -> Content
    ) {
        self.variant = variant
        self.padding = padding
        self.content = content()
    }

    private var fillColor: Color {
        switch variant {
        case .standard: OrbitColors.cardSurface(scheme)
        case .elevated: OrbitColors.elevatedCardSurface(scheme)
        case .subtle: OrbitColors.subtleWell(scheme)
        }
    }

    var body: some View {
        content
            .padding(padding)
            .background(fillColor, in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.medium, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: OrbitTheme.Radius.medium, style: .continuous)
                    .stroke(variant == .elevated ? OrbitColors.strongHairline(scheme) : OrbitColors.hairline(scheme), lineWidth: 0.75)
            }
            .shadow(
                color: variant == .subtle ? .clear : OrbitTheme.Shadow.cardColor(scheme, reducedTransparency: reduceTransparency),
                radius: OrbitTheme.Shadow.cardRadius(scheme),
                y: OrbitTheme.Shadow.cardYOffset(scheme)
            )
    }
}

struct OrbitPopoverSurface<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(OrbitTheme.Spacing.standard)
            .background(OrbitColors.windowCanvas(scheme))
    }
}

/// Clean native macOS pane header — no uppercase eyebrow kicker.
/// Displays the page title and concise metadata subtitle with balanced vertical spacing.
struct OrbitSectionHeader: View {
    @Environment(\.colorScheme) private var scheme
    let eyebrow: String
    let title: String
    let detail: String

    init(eyebrow: String = "", title: String, detail: String) {
        self.eyebrow = eyebrow
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(OrbitTypography.pageTitle)
                .tracking(-0.35)
                .foregroundStyle(OrbitColors.primaryInk(scheme))
            Text(detail)
                .font(OrbitTypography.subheadline)
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

struct OrbitPill: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let tint: Color
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: OrbitTheme.Icon.compactGap) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7.5)
        .padding(.vertical, 3)
        .background(tint.opacity(scheme == .dark ? 0.15 : 0.10), in: Capsule())
        .overlay {
            Capsule().stroke(tint.opacity(scheme == .dark ? 0.24 : 0.15), lineWidth: 0.75)
        }
    }
}

struct OrbitKeycap: View {
    @Environment(\.colorScheme) private var scheme
    let label: String

    var body: some View {
        Text(label)
            .font(OrbitTypography.keycap)
            .foregroundStyle(OrbitColors.secondaryInk(scheme))
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(
                scheme == .dark ? Color.white.opacity(0.08) : Color.white,
                in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.chip, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: OrbitTheme.Radius.chip, style: .continuous)
                    .stroke(OrbitColors.strongHairline(scheme), lineWidth: 0.75)
            }
            .shadow(color: .black.opacity(scheme == .dark ? 0.22 : 0.06), radius: 0.5, y: 1)
            .accessibilityLabel("Shortcut \(label)")
    }
}

struct OrbitPrimaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .foregroundStyle(OrbitColors.onAccentInk(scheme))
            .background(
                OrbitColors.primaryIndigo(scheme).opacity(isEnabled ? (configuration.isPressed ? 0.86 : 1.0) : 0.42),
                in: Capsule()
            )
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(reduceMotion ? nil : OrbitTheme.Motion.quick, value: configuration.isPressed)
    }
}

struct OrbitSecondaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .padding(.horizontal, 13)
            .padding(.vertical, 6.5)
            .foregroundStyle(OrbitColors.primaryInk(scheme))
            .background(
                OrbitColors.cardSurface(scheme).opacity(configuration.isPressed ? 0.82 : 1.0),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(OrbitColors.hairline(scheme), lineWidth: 1)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(reduceMotion ? nil : OrbitTheme.Motion.quick, value: configuration.isPressed)
    }
}

struct OrbitDestructiveButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let danger = OrbitColors.danger(scheme)
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .padding(.horizontal, 13)
            .padding(.vertical, 6.5)
            .foregroundStyle(danger)
            .background(danger.opacity(configuration.isPressed ? 0.22 : 0.12), in: Capsule())
            .overlay {
                Capsule().stroke(danger.opacity(0.28), lineWidth: 1)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(reduceMotion ? nil : OrbitTheme.Motion.quick, value: configuration.isPressed)
    }
}

struct OrbitGhostButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .foregroundStyle(OrbitColors.secondaryInk(scheme))
            .background(
                configuration.isPressed ? OrbitColors.subtleWell(scheme) : Color.clear,
                in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.button, style: .continuous)
            )
    }
}

struct OrbitMotionScope: ViewModifier {
    @AppStorage(OrbitPreferenceKey.motionPreference) private var motionPreference = OrbitMotionPreference.system.rawValue
    @AppStorage(OrbitPreferenceKey.animationSpeed) private var animationSpeed = OrbitAnimationSpeed.regular.rawValue
    @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

    func body(content: Content) -> some View {
        let reduceMotion = systemReducedMotion
            || OrbitMotionPreference.from(storedValue: motionPreference) == .reduced
            || OrbitAnimationSpeed.from(storedValue: animationSpeed) == .off
        content.transaction { transaction in
            if reduceMotion { transaction.animation = nil }
        }
    }
}

extension View {
    func orbitMotionScope() -> some View { modifier(OrbitMotionScope()) }
}

// MARK: - Native macOS Grouped-Inset Settings Components

struct OrbitGroupedSection<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let title: String?
    let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                OrbitRowDivider()
            }
            content
        }
        .background(
            OrbitColors.groupedSurface(scheme),
            in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.control, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: OrbitTheme.Radius.control, style: .continuous)
                .stroke(OrbitColors.hairline(scheme), lineWidth: 0.75)
        }
    }
}

struct OrbitRowDivider: View {
    @Environment(\.colorScheme) private var scheme
    var inset: CGFloat = 0
    var body: some View {
        Rectangle()
            .fill(OrbitColors.hairline(scheme))
            .frame(height: 0.75)
            .padding(.leading, inset)
    }
}

struct OrbitSettingsRow<Accessory: View>: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    var subtitle: String? = nil
    var symbol: String? = nil
    var symbolTint: Color? = nil
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(spacing: OrbitTheme.Icon.rowGap) {
            if let symbol {
                OrbitRowIcon(
                    systemName: symbol,
                    tint: symbolTint ?? OrbitColors.secondaryInk(scheme),
                    pointSize: 13.5,
                    slotWidth: OrbitTheme.Icon.inlineSlot
                )
            }
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(OrbitTypography.body)
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                if let subtitle {
                    Text(subtitle)
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 14)
            accessory
        }
        .padding(.horizontal, 14)
        .padding(.vertical, subtitle == nil ? 9 : 10.5)
        .frame(minHeight: 42)
    }
}

struct OrbitShortcutRow: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let keyLabel: String
    var badge: String? = nil
    var badgeTint: Color? = nil
    var onClear: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: OrbitTheme.Icon.rowGap) {
            Text(title)
                .font(OrbitTypography.body)
                .foregroundStyle(OrbitColors.primaryInk(scheme))
            Spacer(minLength: 12)
            if let badge, let badgeTint {
                OrbitPill(title: badge, tint: badgeTint)
            }
            OrbitKeycap(label: keyLabel)
            if let onClear {
                Button(action: onClear) {
                    Image(systemName: "trash")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Disable shortcut")
                .accessibilityLabel("Disable \(title)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
        .frame(minHeight: 40)
    }
}
