import SwiftUI

struct MetricCard: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false
    let title: String
    let value: String
    let detail: String
    let icon: String
    let tint: Color
    let progress: Double?
    var showRing: Bool = false
    var action: (() -> Void)? = nil

    private var clamped: Double {
        guard let progress else { return 0 }
        return min(max(progress.isFinite ? progress : 0, 0), 1)
    }

    var body: some View {
        if let action {
            Button(action: action) {
                cardBody(isInteractive: true)
            }
            .buttonStyle(MetricCardButtonStyle(reduceMotion: reduceMotion))
            .onHover { isHovering = $0 }
            .accessibilityLabel("\(title): \(value)")
            .accessibilityValue(detail)
            .accessibilityHint("Opens \(title) details.")
        } else {
            cardBody(isInteractive: false)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(title): \(value)")
                .accessibilityValue(detail)
        }
    }

    private func cardBody(isInteractive: Bool) -> some View {
        OrbitCard(variant: (isInteractive && isHovering) ? .elevated : .standard, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: OrbitTheme.Spacing.compact) {
                    OrbitIconBadge(systemName: icon, tint: tint, size: 24)
                    Text(title)
                        .font(OrbitTypography.caption.weight(.medium))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    if showRing {
                        OrbitRingGauge(value: clamped, tint: tint, size: 24, lineWidth: 3)
                    }
                    if isInteractive {
                        Image(systemName: "chevron.right")
                            .font(.system(size: OrbitIconScale.small, weight: .semibold))
                            .foregroundStyle(isHovering ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme))
                            .offset(x: (isHovering && !reduceMotion) ? 1.5 : 0)
                            .animation(OrbitMotion.resolve(systemReduceMotion: reduceMotion, kind: .quick), value: isHovering)
                    }
                }

                Text(value)
                    .font(OrbitTypography.metricLarge)
                    .tracking(-0.4)
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .frame(minHeight: 34, alignment: .leading)

                GeometryReader { proxy in
                    if progress != nil {
                        ZStack(alignment: .leading) {
                            Capsule().fill(OrbitColors.surfaceMuted(scheme))
                            Capsule()
                                .fill(tint)
                                .frame(width: max(clamped > 0 ? 5 : 0, proxy.size.width * clamped))
                        }
                    } else {
                        Color.clear
                    }
                }
                .frame(height: 5)

                Text(detail)
                    .font(OrbitTypography.caption)
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: OrbitTheme.Radius.large, style: .continuous))
    }
}

private struct MetricCardButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(OrbitMotion.resolve(systemReduceMotion: reduceMotion, kind: .quick), value: configuration.isPressed)
    }
}
