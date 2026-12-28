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
            if reduceTransparency {
                OrbitColors.cardSurface(scheme)
            } else {
                VisualEffectBackground(material: .popover, blendingMode: .behindWindow, state: .active, cornerRadius: 16)
            }

            VStack(spacing: 0) {
                // Header row
                HStack(spacing: 12) {
                    OrbitMark(size: 44, style: .appBadge)
                        .shadow(color: .black.opacity(0.16), radius: 6, y: 2)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(notice.titleText)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(notice.headline)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

                Rectangle()
                    .fill(Color.primary.opacity(scheme == .dark ? 0.12 : 0.09))
                    .frame(height: 0.75)

                // Footer action strip
                HStack(spacing: 0) {
                    Button(action: onReleaseNotes) {
                        HStack(spacing: OrbitTheme.Icon.labelGap) {
                            Image(systemName: "list.clipboard")
                                .font(.system(size: 12.5, weight: .medium))
                            Text("Release Notes")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(ToastButtonStyle())

                    Rectangle()
                        .fill(Color.primary.opacity(scheme == .dark ? 0.11 : 0.08))
                        .frame(width: 0.75, height: 20)

                    if case .updateAvailable(let downloadURL) = notice.kind, let url = downloadURL, let onPrimaryAction {
                        Button {
                            onPrimaryAction(url)
                        } label: {
                            HStack(spacing: OrbitTheme.Icon.labelGap) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.system(size: 12.5, weight: .medium))
                                Text("Update")
                                    .font(.system(size: 12.5, weight: .semibold))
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
                                    .font(.system(size: 12.5, weight: .medium))
                                Text("Dismiss")
                                    .font(.system(size: 12.5, weight: .medium))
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
        .frame(width: 340, height: 118)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.primary.opacity(scheme == .dark ? 0.18 : 0.12), lineWidth: 0.75)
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
