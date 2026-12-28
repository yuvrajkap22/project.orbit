import SwiftUI
import AppKit
import OrbitCore

struct ReleaseNotesView: View {
    @Environment(\.colorScheme) private var scheme
    @AppStorage(OrbitPreferenceKey.appearance) private var appearance = OrbitAppearanceMode.system.rawValue

    let notes: OrbitReleaseNotes
    var downloadURL: URL? = nil
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                OrbitMark(size: 48, style: .appBadge)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Orbit v\(notes.version)")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    HStack(spacing: 6) {
                        Text(notes.headline)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    }
                    if !notes.dateLabel.isEmpty {
                        Text(notes.dateLabel)
                            .font(.system(size: 11, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 18)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("What’s New")
                        .font(OrbitTypography.cardTitle)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .padding(.bottom, 2)

                    ForEach(Array(notes.highlights.enumerated()), id: \.offset) { _, line in
                        HStack(alignment: .top, spacing: OrbitTheme.Icon.rowGap) {
                            OrbitRowIcon(
                                systemName: "checkmark.circle.fill",
                                tint: OrbitColors.controlAccent,
                                pointSize: 12.5,
                                slotWidth: 16
                            )
                            Text(line)
                                .font(OrbitTypography.body)
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            HStack {
                if let url = downloadURL {
                    Button {
                        NSWorkspace.shared.open(url)
                        onClose()
                    } label: {
                        Label("Download Update", systemImage: "arrow.down.circle.fill")
                    }
                    .buttonStyle(OrbitPrimaryButtonStyle())
                }
                Spacer()
                if downloadURL == nil {
                    Button("Done", action: onClose)
                        .buttonStyle(OrbitPrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Done", action: onClose)
                        .buttonStyle(OrbitSecondaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 480, height: 420)
        .background(OrbitColors.windowCanvas(scheme))
        .preferredColorScheme(OrbitAppearanceMode.from(storedValue: appearance).preferredColorScheme)
    }
}
