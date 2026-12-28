import SwiftUI

struct OrbitEmptyState: View {
    @Environment(\.colorScheme) private var scheme
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        OrbitGroupedSection {
            VStack(spacing: OrbitTheme.Spacing.tight) {
                OrbitIconBadge(systemName: symbol, tint: OrbitColors.controlAccent, size: 38)
                VStack(spacing: 3) {
                    Text(title)
                        .font(OrbitTypography.sectionTitle)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .multilineTextAlignment(.center)
                    Text(message)
                        .font(OrbitTypography.subheadline)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 400)
                }
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .buttonStyle(OrbitSecondaryButtonStyle())
                        .padding(.top, 2)
                }
            }
            .padding(OrbitTheme.Spacing.generous)
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .contain)
    }
}

struct OrbitErrorState: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let message: String
    var retryTitle: String = "Try again"
    var onRetry: (() -> Void)? = nil

    var body: some View {
        OrbitCard(padding: OrbitTheme.Spacing.standard) {
            HStack(alignment: .top, spacing: OrbitTheme.Spacing.tight) {
                OrbitIconBadge(systemName: "exclamationmark.triangle.fill", tint: OrbitColors.danger(scheme), size: 36)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(OrbitTypography.cardTitle)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                    Text(message)
                        .font(OrbitTypography.subheadline)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                }
                Spacer(minLength: 0)
                if let onRetry {
                    Button(retryTitle, action: onRetry)
                        .buttonStyle(OrbitSecondaryButtonStyle())
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct OrbitLoadingState: View {
    @Environment(\.colorScheme) private var scheme
    let label: String

    var body: some View {
        HStack(spacing: OrbitTheme.Spacing.compact) {
            ProgressView()
                .controlSize(.small)
                .tint(OrbitColors.accent(scheme))
            Text(label)
                .font(OrbitTypography.subheadline)
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}
