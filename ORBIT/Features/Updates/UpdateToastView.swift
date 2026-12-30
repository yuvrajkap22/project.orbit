import SwiftUI
import AppKit
import OrbitCore

/// Native frosted floating update banner anchored top-right right beneath the macOS menu bar.
/// Follows `apple-design-skill` (`liquid-glass.md`, `materials.md`, `notifications.md`):
/// single `.popover` vibrancy layer, razor hairline divider, high-contrast action pair.
struct UpdateToastView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(OrbitPreferenceKey.appearance) private var appearance = OrbitAppearanceMode.system.rawValue

    let notice: OrbitUpdateNotice
    let onReleaseNotes: () -> Void
    let onPrimaryAction: ((URL) -> Void)?
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            OrbitColors.cardSurface(scheme)

            VStack(spacing: 0) {
                // Header row
                HStack(spacing: 12) {
                    OrbitMark(size: 44, style: .appBadge)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(notice.titleText)
                            .font(OrbitTypography.body.weight(.semibold))
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                            .lineLimit(1)
                        Text(notice.headline)
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)

                Rectangle()
                    .fill(OrbitColors.hairline(scheme))
                    .frame(height: 1)

                // Footer action strip
                HStack(spacing: 0) {
                    Button(action: onReleaseNotes) {
                        HStack(spacing: OrbitTheme.Icon.labelGap) {
                            Image(systemName: "list.clipboard")
                                .font(.system(size: OrbitIconScale.regular, weight: .medium))
                            Text("Release Notes")
                                .font(OrbitTypography.body.weight(.medium))
                        }
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(ToastButtonStyle())

                    Rectangle()
                        .fill(OrbitColors.hairline(scheme))
                        .frame(width: 1, height: 20)

                    if case .updateAvailable(let downloadURL, _) = notice.kind, let url = downloadURL, let onPrimaryAction {
                        Button {
                            onPrimaryAction(url)
                        } label: {
                            HStack(spacing: OrbitTheme.Icon.labelGap) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.system(size: OrbitIconScale.regular, weight: .medium))
                                Text("Update")
                                    .font(OrbitTypography.body.weight(.semibold))
                            }
                            .foregroundStyle(OrbitColors.controlAccent)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(ToastButtonStyle())
                    } else {
                        Button(action: onDismiss) {
                            HStack(spacing: OrbitTheme.Icon.labelGap) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: OrbitIconScale.regular, weight: .medium))
                                Text("Dismiss")
                                    .font(OrbitTypography.body.weight(.medium))
                            }
                            .foregroundStyle(OrbitColors.danger(scheme))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(ToastButtonStyle())
                    }
                }
                .frame(height: 40)
            }
        }
        .frame(width: 340)
        .frame(minHeight: 118)
        .clipShape(RoundedRectangle(cornerRadius: OrbitTheme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: OrbitTheme.Radius.large, style: .continuous)
                .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
        }
        .preferredColorScheme(OrbitAppearanceMode.from(storedValue: appearance).preferredColorScheme)
    }
}

private struct ToastButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                configuration.isPressed
                    ? Color.primary.opacity(scheme == .dark ? 0.10 : 0.07)
                    : Color.clear
            )
    }
}
