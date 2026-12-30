import AppKit
import SwiftUI
import OrbitCore

/// Local-only Clipboard History view following the `Orbit Bento` brand identity:
/// flat crisp cards, `1px` hairlines, `#5842F4` primary accents, `#D2F865` status badge,
/// and tabular monospaced counts/timestamps. Zero uploads, zero blur shaders.
struct ClipboardView: View {
    @ObservedObject var clipboard: ClipboardMonitorService
    @Environment(\.colorScheme) private var scheme

    @State private var query = ""
    @State private var selectedKind: ClipboardContentKind? = nil
    @State private var favoritesOnly = false
    @State private var justCopiedID: UUID?
    @State private var confirmClear = false
    @State private var showPrivacySettings = false

    private var filteredItems: [ClipboardItem] {
        ClipboardLogic.filterAndSort(
            clipboard.items,
            query: query,
            kind: selectedKind,
            favoritesOnly: favoritesOnly
        )
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                OrbitPageHeader(
                    title: "Clipboard",
                    subtitle: "History stays strictly on this Mac. Concealed types & password managers are skipped.",
                    badgeTitle: clipboard.config.isPaused ? "Paused" : "Local only",
                    badgeTint: clipboard.config.isPaused ? OrbitColors.warning(scheme) : OrbitColors.lime(scheme),
                    badgeInk: OrbitColors.onLimeInk
                ) {
                    HStack(spacing: 8) {
                        Button {
                            clipboard.setPaused(!clipboard.config.isPaused)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: clipboard.config.isPaused ? "play.fill" : "pause.fill")
                                    .font(.system(size: OrbitIconScale.small, weight: .semibold))
                                Text(clipboard.config.isPaused ? "Resume" : "Pause")
                                    .font(OrbitTypography.subheadline)
                                    .fontWeight(.semibold)
                            }
                            .foregroundStyle(clipboard.config.isPaused ? .white : OrbitColors.primaryInk(scheme))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                clipboard.config.isPaused ? OrbitColors.primaryIndigo(scheme) : OrbitColors.cardSurface(scheme),
                                in: Capsule()
                            )
                            .overlay {
                                if !clipboard.config.isPaused {
                                    Capsule().stroke(OrbitColors.hairline(scheme), lineWidth: 1)
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        Button {
                            showPrivacySettings.toggle()
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: OrbitIconScale.regular, weight: .medium))
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                                .frame(width: 34, height: 34)
                                .background(OrbitColors.cardSurface(scheme), in: Circle())
                                .overlay { Circle().stroke(OrbitColors.hairline(scheme), lineWidth: 1) }
                        }
                        .buttonStyle(.plain)
                        .help("Clipboard retention & privacy settings")
                        .accessibilityLabel("Clipboard privacy settings")
                        .popover(isPresented: $showPrivacySettings, arrowEdge: .bottom) {
                            ClipboardPreferencesPopover(clipboard: clipboard)
                        }

                        Button {
                            confirmClear = true
                        } label: {
                            Text("Clear")
                                .font(OrbitTypography.caption.weight(.medium))
                                .foregroundStyle(OrbitColors.danger(scheme))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background(OrbitColors.cardSurface(scheme), in: Capsule())
                                .overlay { Capsule().stroke(OrbitColors.hairline(scheme), lineWidth: 1) }
                        }
                        .buttonStyle(.plain)
                        .disabled(clipboard.items.isEmpty && clipboard.storageNotice == nil)
                    }
                }

                if let notice = clipboard.storageNotice {
                    HStack(spacing: 10) {
                        Image(systemName: clipboard.isPersistencePaused ? "lock.trianglebadge.exclamationmark" : "info.circle")
                            .font(.system(size: OrbitIconScale.regular))
                            .foregroundStyle(clipboard.isPersistencePaused ? OrbitColors.warning(scheme) : OrbitColors.primaryIndigo(scheme))
                        Text(notice)
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                        Spacer()
                        if clipboard.isPersistencePaused {
                            Button("Retry") {
                                clipboard.retryStorageLoad()
                            }
                            .buttonStyle(OrbitSecondaryButtonStyle())
                        }
                        Button {
                            clipboard.storageNotice = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: OrbitIconScale.small, weight: .semibold))
                                .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Dismiss clipboard notice")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        (clipboard.isPersistencePaused ? OrbitColors.warning(scheme) : OrbitColors.primaryIndigo(scheme)).opacity(0.10),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                }

                if let skipped = clipboard.lastSkippedReason {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.circle")
                            .font(.system(size: OrbitIconScale.regular))
                            .foregroundStyle(OrbitColors.warning(scheme))
                        Text(skipped)
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        Spacer()
                        Button {
                            clipboard.lastSkippedReason = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: OrbitIconScale.small, weight: .semibold))
                                .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Dismiss skipped item notice")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                // Summary KPI bento strip
                HStack(spacing: 14) {
                    clipboardStatCard("Saved", value: "\(clipboard.items.count)", detail: "cap \(clipboard.config.maxItems)")
                    clipboardStatCard("Pinned", value: "\(clipboard.items.filter(\.isPinned).count)", detail: "exempt from expiry")
                    clipboardStatCard("Retention", value: clipboard.config.retention.rawValue, detail: "auto-pruned locally")
                    clipboardStatCard("Excluded apps", value: "\(clipboard.config.excludedBundleIdentifiers.count)", detail: "password managers")
                }

                // Search + filter bar bento card
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: OrbitIconScale.regular))
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            TextField("Search copied text, URLs, or source app", text: $query)
                                .textFieldStyle(.plain)
                                .font(OrbitTypography.body)
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                            if !query.isEmpty {
                                Button { query = "" } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Clear search")
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(OrbitColors.subtleWell(scheme), in: Capsule())
                        .overlay {
                            Capsule().strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
                        }

                        filterPill(label: "All", isActive: selectedKind == nil && !favoritesOnly) {
                            selectedKind = nil
                            favoritesOnly = false
                        }
                        ForEach(ClipboardContentKind.allCases) { kind in
                            filterPill(label: kind.rawValue, isActive: selectedKind == kind) {
                                selectedKind = (selectedKind == kind) ? nil : kind
                            }
                        }
                        filterPill(label: "Favorites", isActive: favoritesOnly, icon: "star.fill") {
                            favoritesOnly.toggle()
                        }
                    }

                    if filteredItems.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: OrbitIconScale.hero, weight: .light))
                                .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                            Text(clipboard.items.isEmpty ? "No clipboard items yet" : "No items match your filter")
                                .font(OrbitTypography.body.weight(.semibold))
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                            Text(clipboard.items.isEmpty
                                 ? "Copy text, links, or images anywhere on macOS to capture them locally here."
                                 : "Clear the search query or switch category filters.")
                                .font(OrbitTypography.caption)
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 44)
                    } else {
                        LazyVStack(spacing: 8) {
                            ForEach(filteredItems) { item in
                                ClipboardItemRow(
                                    item: item,
                                    thumbnail: clipboard.thumbnailCache[item.id],
                                    isJustCopied: justCopiedID == item.id,
                                    onCopy: {
                                        clipboard.copyToPasteboard(item)
                                        justCopiedID = item.id
                                        Task {
                                            try? await Task.sleep(for: .milliseconds(1200))
                                            if justCopiedID == item.id { justCopiedID = nil }
                                        }
                                    },
                                    onTogglePin: { clipboard.togglePin(id: item.id) },
                                    onToggleFavorite: { clipboard.toggleFavorite(id: item.id) },
                                    onDelete: { clipboard.deleteItem(id: item.id) }
                                )
                                .onAppear {
                                    if item.kind == .image {
                                        clipboard.requestThumbnail(for: item)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(18)
                .background(OrbitColors.cardSurface(scheme), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(OrbitColors.hairline(scheme), lineWidth: 1)
                }

                // Honest privacy footnote
                Text("Note: Orbit checks standard concealed pasteboard markers and excluded password managers, but no app can detect every sensitive string automatically. Pause anytime before copying secrets.")
                    .font(OrbitTypography.caption)
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .padding(.horizontal, 6)
            }
            .padding(8)
        }
        .confirmationDialog(
            "Clear clipboard history?",
            isPresented: $confirmClear,
            titleVisibility: .visible
        ) {
            Button("Clear Unpinned Items", role: .destructive) {
                clipboard.clearHistory(keepPinned: true)
            }
            Button("Clear Everything (Including Pinned)", role: .destructive) {
                clipboard.clearHistory(keepPinned: false)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Clearing everything also removes encrypted images, migration backups, and any corrupt file copies. This cannot be undone.")
        }
    }

    private func clipboardStatCard(_ label: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(OrbitTypography.caption.weight(.medium))
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
            Text(value)
                .font(OrbitTypography.mono.weight(.semibold))
                .foregroundStyle(OrbitColors.primaryInk(scheme))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(detail)
                .font(OrbitTypography.caption)
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(OrbitColors.cardSurface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(OrbitColors.hairline(scheme), lineWidth: 1)
        }
    }

    private func filterPill(label: String, isActive: Bool, icon: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon).font(.system(size: OrbitIconScale.small))
                }
                Text(label)
                    .font(OrbitTypography.caption.weight(isActive ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? OrbitColors.onInkPill(scheme) : OrbitColors.secondaryInk(scheme))
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(isActive ? OrbitColors.inkPill(scheme) : OrbitColors.subtleWell(scheme), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct ClipboardItemRow: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isHovering = false

    let item: ClipboardItem
    let thumbnail: NSImage?
    let isJustCopied: Bool
    let onCopy: () -> Void
    let onTogglePin: () -> Void
    let onToggleFavorite: () -> Void
    let onDelete: () -> Void

    private static let timeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    var body: some View {
        HStack(spacing: 12) {
            // Content icon or small image preview
            if item.kind == .image, let nsImage = thumbnail {
                Image(nsImage: nsImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(OrbitColors.hairline(scheme), lineWidth: 1)
                    }
            } else {
                Image(systemName: item.kind.symbol)
                    .font(.system(size: OrbitIconScale.regular, weight: .semibold))
                    .foregroundStyle(OrbitColors.primaryIndigo(scheme))
                    .frame(width: 36, height: 36)
                    .background(OrbitColors.cardSurface(scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(OrbitColors.hairline(scheme), lineWidth: 1)
                    }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.previewText)
                    .font(OrbitTypography.body.weight(.medium))
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .lineLimit(2)
                    .truncationMode(.tail)

                HStack(spacing: 8) {
                    Text(item.kind.rawValue)
                        .font(OrbitTypography.mono.weight(.semibold))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    if let source = item.sourceAppName, !source.isEmpty {
                        Text("· \(source)")
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            .lineLimit(1)
                    }
                    Text("· \(Self.timeFormatter.localizedString(for: item.createdAt, relativeTo: .now))")
                        .font(OrbitTypography.mono)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 4) {
                Button(action: onCopy) {
                    Text(isJustCopied ? "Copied" : "Copy")
                        .font(OrbitTypography.caption.weight(.semibold))
                        .foregroundStyle(isJustCopied ? OrbitColors.onLimeInk : .white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(
                            isJustCopied ? OrbitColors.lime(scheme) : OrbitColors.primaryIndigo(scheme),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)

                iconButton(
                    systemName: item.isPinned ? "pin.fill" : "pin",
                    active: item.isPinned,
                    tint: OrbitColors.primaryIndigo(scheme),
                    help: item.isPinned ? "Unpin item" : "Pin item"
                ) { onTogglePin() }

                iconButton(
                    systemName: item.isFavorite ? "star.fill" : "star",
                    active: item.isFavorite,
                    tint: OrbitColors.warning(scheme),
                    help: item.isFavorite ? "Remove favorite" : "Mark favorite"
                ) { onToggleFavorite() }

                OrbitCloseCircleButton(
                    action: onDelete,
                    accessibilityLabel: "Delete clipboard item",
                    helpText: "Delete item"
                )
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            isHovering ? OrbitColors.surfaceMuted(scheme).opacity(0.65) : OrbitColors.subtleWell(scheme),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay {
            if item.isPinned {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(OrbitColors.primaryIndigo(scheme).opacity(0.35), lineWidth: 1)
            }
        }
        .onHover { isHovering = $0 }
    }

    private func iconButton(
        systemName: String,
        active: Bool,
        tint: Color,
        isDestructive: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: OrbitIconScale.small, weight: .semibold))
                .foregroundStyle(active ? tint : (isDestructive && isHovering ? OrbitColors.danger(scheme) : OrbitColors.secondaryInk(scheme)))
                .frame(width: 26, height: 26)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct ClipboardPreferencesPopover: View {
    @ObservedObject var clipboard: ClipboardMonitorService
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Clipboard Privacy & Retention")
                .font(OrbitTypography.body.weight(.semibold))
                .foregroundStyle(OrbitColors.primaryInk(scheme))

            Divider()

            HStack {
                Text("Retention")
                    .font(OrbitTypography.caption)
                Spacer()
                OrbitPillMenu(clipboard.config.retention.rawValue) {
                    ForEach(ClipboardRetentionPolicy.allCases) { policy in
                        Button(policy.rawValue) {
                            var updated = clipboard.config
                            updated.retention = policy
                            clipboard.updateConfig(updated)
                        }
                    }
                }
            }

            HStack {
                Text("History cap")
                    .font(OrbitTypography.caption)
                Spacer()
                OrbitPillMenu("\(clipboard.config.maxItems) items") {
                    ForEach([25, 50, 100, 250, 500], id: \.self) { cap in
                        Button("\(cap) items") {
                            var updated = clipboard.config
                            updated.maxItems = cap
                            clipboard.updateConfig(updated)
                        }
                    }
                }
            }

            Toggle(
                "Skip concealed/password types",
                isOn: Binding(
                    get: { clipboard.config.ignoreConcealedTypes },
                    set: { value in
                        var updated = clipboard.config
                        updated.ignoreConcealedTypes = value
                        clipboard.updateConfig(updated)
                    }
                )
            )
            .font(OrbitTypography.caption)
            .tint(OrbitColors.primaryIndigo(scheme))

            Toggle(
                "Store copied images (≤512 KB)",
                isOn: Binding(
                    get: { clipboard.config.storeImages },
                    set: { value in
                        var updated = clipboard.config
                        updated.storeImages = value
                        clipboard.updateConfig(updated)
                    }
                )
            )
            .font(OrbitTypography.caption)
            .tint(OrbitColors.primaryIndigo(scheme))
        }
        .padding(16)
        .frame(width: 280)
        .background(OrbitColors.cardSurface(scheme))
    }
}
