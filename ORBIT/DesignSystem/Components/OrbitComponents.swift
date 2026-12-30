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

    private var cornerRadius: CGFloat {
        variant == .subtle ? OrbitTheme.Radius.control : OrbitTheme.Radius.large
    }

    var body: some View {
        content
            .padding(padding)
            .background(fillColor, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(variant == .elevated ? OrbitColors.strongHairline(scheme) : OrbitColors.hairline(scheme), lineWidth: 1)
            }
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

/// Uniform page header used on every main Orbit screen for identical title position, padding, and alignment.
struct OrbitPageHeader<Trailing: View>: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let subtitle: String
    let badgeTitle: String?
    let badgeTint: Color?
    let badgeInk: Color?
    @ViewBuilder let trailing: Trailing

    init(
        title: String,
        subtitle: String,
        badgeTitle: String? = nil,
        badgeTint: Color? = nil,
        badgeInk: Color? = nil,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.badgeTitle = badgeTitle
        self.badgeTint = badgeTint
        self.badgeInk = badgeInk
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 10) {
                    Text(title)
                        .font(OrbitTypography.pageTitle)
                        .tracking(-0.35)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .lineLimit(1)
                    if let badgeTitle, !badgeTitle.isEmpty {
                        Text(badgeTitle)
                            .font(OrbitTypography.captionMedium)
                            .foregroundStyle(badgeInk ?? OrbitColors.onLimeInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(badgeTint ?? OrbitColors.lime(scheme), in: Capsule())
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                Text(subtitle)
                    .font(OrbitTypography.subheadline)
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.bottom, 2)
    }
}

/// Clean native macOS pane header — delegates to `OrbitPageHeader`.
struct OrbitSectionHeader: View {
    let eyebrow: String
    let title: String
    let detail: String

    init(eyebrow: String = "", title: String, detail: String) {
        self.eyebrow = eyebrow
        self.title = title
        self.detail = detail
    }

    var body: some View {
        OrbitPageHeader(title: title, subtitle: detail)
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
                    .font(.system(size: OrbitIconScale.small, weight: .semibold))
            }
            Text(title)
                .font(OrbitTypography.caption.weight(.medium))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tint.opacity(scheme == .dark ? 0.16 : 0.12), in: Capsule())
        .overlay {
            Capsule().strokeBorder(tint.opacity(scheme == .dark ? 0.28 : 0.20), lineWidth: 1)
        }
    }
}

struct OrbitKeycap: View {
    @Environment(\.colorScheme) private var scheme
    let label: String

    var body: some View {
        Text(label)
            .font(OrbitTypography.keycap)
            .monospacedDigit()
            .foregroundStyle(OrbitColors.secondaryInk(scheme))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                scheme == .dark ? OrbitColors.elevatedCardSurface(scheme) : OrbitColors.subtleWell(scheme),
                in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.chip, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: OrbitTheme.Radius.chip, style: .continuous)
                    .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
            }
            .accessibilityLabel("Shortcut \(label)")
    }
}

struct OrbitPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        OrbitPrimaryButtonBody(configuration: configuration)
    }
}

private struct OrbitPrimaryButtonBody: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false
    let configuration: ButtonStyle.Configuration

    var body: some View {
        let opacity: Double = {
            if !isEnabled { return 0.42 }
            if configuration.isPressed { return 0.86 }
            if isHovering { return 0.92 }
            return 1.0
        }()
        configuration.label
            .font(OrbitTypography.body.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .foregroundStyle(OrbitColors.onAccentInk(scheme))
            .background(OrbitColors.primaryIndigo(scheme), in: Capsule())
            .opacity(opacity)
            .onHover { isHovering = $0 }
            .animation(OrbitMotion.resolve(systemReduceMotion: reduceMotion, kind: .quick), value: opacity)
    }
}

struct OrbitSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        OrbitSecondaryButtonBody(configuration: configuration)
    }
}

private struct OrbitSecondaryButtonBody: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false
    let configuration: ButtonStyle.Configuration

    var body: some View {
        configuration.label
            .font(OrbitTypography.body.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(isHovering && isEnabled ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme))
            .background(
                OrbitColors.subtleWell(scheme),
                in: Capsule()
            )
            .overlay {
                Capsule().strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.84 : 1.0) : 0.45)
            .onHover { isHovering = $0 }
            .animation(OrbitMotion.resolve(systemReduceMotion: reduceMotion, kind: .quick), value: isHovering)
    }
}

struct OrbitDestructiveButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        OrbitDestructiveButtonBody(configuration: configuration)
    }
}

private struct OrbitDestructiveButtonBody: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false
    let configuration: ButtonStyle.Configuration

    var body: some View {
        let danger = OrbitColors.danger(scheme)
        let active = isHovering || configuration.isPressed
        configuration.label
            .font(OrbitTypography.body.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(active && isEnabled ? Color.white : danger)
            .background(active && isEnabled ? danger : danger.opacity(0.12), in: Capsule())
            .overlay {
                Capsule().strokeBorder(danger.opacity(active ? 1.0 : 0.28), lineWidth: 1)
            }
            .opacity(isEnabled ? 1.0 : 0.45)
            .onHover { isHovering = $0 }
            .animation(OrbitMotion.resolve(systemReduceMotion: reduceMotion, kind: .quick), value: active)
    }
}

struct OrbitGhostButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(OrbitTypography.caption.weight(.medium))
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
                    .font(OrbitTypography.body.weight(.semibold))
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
            in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.large, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: OrbitTheme.Radius.large, style: .continuous)
                .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
        }
    }
}

struct OrbitRowDivider: View {
    @Environment(\.colorScheme) private var scheme
    var inset: CGFloat = 0
    var body: some View {
        Rectangle()
            .fill(OrbitColors.hairline(scheme))
            .frame(height: 1)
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
                OrbitCloseCircleButton(action: onClear, accessibilityLabel: "Disable \(title)", helpText: "Disable shortcut", symbol: "trash")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
        .frame(minHeight: 40)
    }
}
