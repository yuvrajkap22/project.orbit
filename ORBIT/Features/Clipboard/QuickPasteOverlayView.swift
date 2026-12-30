import AppKit
import ApplicationServices
import SwiftUI
import OrbitCore

struct QuickPasteOverlayView: View {
    @ObservedObject var controller: QuickPasteOverlayController
    @ObservedObject var clipboard: ClipboardMonitorService
    @Environment(\.colorScheme) private var scheme
    @AppStorage(OrbitPreferenceKey.appearance) private var appearance = OrbitAppearanceMode.system.rawValue
    @FocusState private var searchFocused: Bool

    private var appearanceMode: OrbitAppearanceMode {
        OrbitAppearanceMode.from(storedValue: appearance)
    }

    private var items: [ClipboardItem] {
        controller.filteredItems
    }

    private var canAutoPaste: Bool {
        AXIsProcessTrusted()
    }

    var body: some View {
        VStack(spacing: 10) {
            // Search bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: OrbitIconScale.regular, weight: .medium))
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                TextField("Search clipboard history…", text: $controller.query)
                    .textFieldStyle(.plain)
                    .font(OrbitTypography.body)
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .focused($searchFocused)
                    .onChange(of: controller.query) { _, _ in
                        controller.selectedIndex = 0
                    }
                if !controller.query.isEmpty {
                    Button {
                        controller.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: OrbitIconScale.small))
                            .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
            }

            // Encrypted-storage error banner
            if clipboard.isPersistencePaused, let notice = clipboard.storageNotice {
                HStack(spacing: 8) {
                    Image(systemName: "lock.trianglebadge.exclamationmark")
                        .font(.system(size: OrbitIconScale.regular))
                        .foregroundStyle(OrbitColors.warning(scheme))
                    Text(notice)
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .lineLimit(2)
                    Spacer()
                    Button("Retry") {
                        clipboard.retryStorageLoad()
                    }
                    .buttonStyle(OrbitSecondaryButtonStyle())
                }
                .padding(10)
                .background(OrbitColors.warning(scheme).opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            // Item list / empty state
            if items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: OrbitIconScale.hero))
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                    Text(controller.query.isEmpty ? "Clipboard history is empty" : "No matches for “\(controller.query)”")
                        .font(OrbitTypography.bodyMedium)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    Text(controller.query.isEmpty ? "Copy text, links, or images to see them here." : "Try another search term.")
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                }
                .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 4) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                let isSelected = index == controller.selectedIndex
                                QuickPasteRow(
                                    item: item,
                                    thumbnail: clipboard.thumbnailCache[item.id],
                                    isSelected: isSelected,
                                    onTap: { controller.commit(item: item) }
                                )
                                .id(index)
                                .onAppear {
                                    if item.kind == .image {
                                        clipboard.requestThumbnail(for: item)
                                    }
                                }
                            }
                        }
                    }
                    .frame(height: 256)
                    .onChange(of: controller.selectedIndex) { _, idx in
                        proxy.scrollTo(idx, anchor: .center)
                    }
                }
            }

            // Inline copy-only / error feedback
            if let message = controller.statusMessage {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .font(.system(size: OrbitIconScale.small))
                        .foregroundStyle(OrbitColors.warning(scheme))
                    Text(message)
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .lineLimit(2)
                    Spacer()
                    if controller.showAccessibilityButton {
                        Button("Open Settings") {
                            controller.dismiss()
                            PermissionCheckService.requestAccessibility()
                        }
                        .buttonStyle(OrbitSecondaryButtonStyle())
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(OrbitColors.warning(scheme).opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // Footer hint
            HStack {
                Text("↑↓ Navigate  ·  ↩ \(canAutoPaste ? "Paste" : "Copy")  ·  Esc Close")
                    .font(OrbitTypography.caption)
                    .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                Spacer()
                Text(clipboard.config.isPaused ? "Paused" : "Encrypted")
                    .font(OrbitTypography.caption)
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
            }
            .padding(.horizontal, 4)
        }
        .padding(14)
        .frame(width: 420)
        .background(OrbitColors.cardSurface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
        }
        .preferredColorScheme(appearanceMode.preferredColorScheme)
        .onAppear {
            Task { @MainActor in
                await Task.yield()
                searchFocused = true
            }
        }
    }
}

private struct QuickPasteRow: View {
    @Environment(\.colorScheme) private var scheme
    let item: ClipboardItem
    let thumbnail: NSImage?
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                if item.kind == .image, let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 30, height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                } else {
                    Image(systemName: item.kind.symbol)
                        .font(.system(size: OrbitIconScale.small, weight: .semibold))
                        .foregroundStyle(isSelected ? OrbitColors.primaryIndigo(scheme) : OrbitColors.secondaryInk(scheme))
                        .frame(width: 30, height: 30)
                        .background(OrbitColors.cardSurface(scheme), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        if item.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: OrbitIconScale.small))
                                .foregroundStyle(OrbitColors.primaryIndigo(scheme))
                        }
                        Text(item.previewText)
                            .font(OrbitTypography.body.weight(isSelected ? .medium : .regular))
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Text(item.sourceAppName ?? item.kind.rawValue)
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                isSelected ? OrbitColors.primaryTint(scheme) : OrbitColors.subtleWell(scheme),
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(isSelected ? OrbitColors.primaryIndigo(scheme).opacity(0.45) : .clear, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.isPinned ? "Pinned, " : "")\(item.previewText)")
    }
}
