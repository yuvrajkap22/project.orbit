import SwiftUI
import AppKit
import OrbitCore

struct DiskAnalyzerView: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme

    @State private var selectedCategory: DiskCategory? = nil
    @State private var query = ""
    @State private var sortBySize = true
    @State private var pendingTrash: DiskItemRecord?

    private var volume: DiskVolumeSnapshot {
        model.diskScanResult?.volume ?? model.snapshot.diskVolume
    }

    private var filteredItems: [DiskItemRecord] {
        let source = model.diskScanResult?.items ?? []
        let filtered = source.filter { item in
            // Avoid double-listing ≥100 MB items in "All" since they already appear under their home folder category.
            let matchesCat: Bool = {
                guard let selectedCategory else { return item.category != .largeFiles }
                return item.category == selectedCategory
            }()
            let matchesQuery = query.isEmpty
                || item.name.localizedCaseInsensitiveContains(query)
                || item.path.localizedCaseInsensitiveContains(query)
            return matchesCat && matchesQuery
        }
        if sortBySize {
            return filtered.sorted { $0.sizeBytes > $1.sizeBytes }
        }
        return filtered.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OrbitTheme.Spacing.comfortable) {
                OrbitPageHeader(
                    title: "Disk Analyzer",
                    subtitle: "\(volume.volumeName) · symlink-safe scanning · recoverable Move to Trash cleanup"
                ) {
                    if model.isScanningDisk {
                        Button("Cancel Scan") {
                            model.cancelDiskScan()
                        }
                        .buttonStyle(OrbitDestructiveButtonStyle())
                    } else {
                        Button {
                            model.startDiskScan()
                        } label: {
                            Label(model.diskScanResult == nil ? "Scan Storage" : "Rescan", systemImage: "magnifyingglass")
                        }
                        .buttonStyle(OrbitPrimaryButtonStyle())
                    }
                }

                // Volume KPI strip
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    MetricCard(
                        title: "Used space",
                        value: OrbitFormat.diskBytes(volume.usedBytes),
                        detail: "\(OrbitFormat.percent(volume.utilization)) of \(OrbitFormat.diskBytes(volume.totalBytes))",
                        icon: "internaldrive.fill",
                        tint: OrbitColors.signal(scheme),
                        progress: volume.utilization,
                        showRing: true
                    )
                    MetricCard(
                        title: "Available",
                        value: OrbitFormat.diskBytes(volume.availableBytes),
                        detail: "Immediately free disk capacity",
                        icon: "checkmark.circle.fill",
                        tint: OrbitColors.accent(scheme),
                        progress: volume.totalBytes == 0 ? 0 : Double(volume.availableBytes) / Double(volume.totalBytes)
                    )
                    MetricCard(
                        title: "Purgeable-aware free",
                        value: OrbitFormat.diskBytes(volume.importantAvailableBytes),
                        detail: "Finder available capacity for important usage",
                        icon: "sparkles",
                        tint: OrbitColors.warning(scheme),
                        progress: volume.totalBytes == 0 ? 0 : Double(volume.importantAvailableBytes) / Double(volume.totalBytes)
                    )
                }

                // Progress card during active scan
                if let progress = model.diskScanProgress {
                    OrbitCard(padding: 14) {
                        HStack(spacing: 12) {
                            ProgressView().controlSize(.small)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Scanning \(progress.currentCategory?.rawValue ?? "storage")…")
                                    .font(OrbitTypography.bodyMedium)
                                Text("\(OrbitFormat.count(progress.scannedItems, singular: "item")) measured · \(OrbitFormat.count(progress.skippedRestricted, singular: "restricted folder")) skipped")
                                    .font(OrbitTypography.caption)
                                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                    .monospacedDigit()
                            }
                            Spacer()
                        }
                    }
                }

                // Categorized summaries
                if let result = model.diskScanResult {
                    let segments: [OrbitBarSegment] = result.categorySummaries
                        .filter { $0.category != .largeFiles && $0.totalBytes > 0 }
                        .map { summary in
                            OrbitBarSegment(
                                id: summary.id,
                                label: summary.category.rawValue,
                                value: Double(summary.totalBytes),
                                displayValue: summary.isPartial
                                    ? "at least \(OrbitFormat.diskBytes(summary.totalBytes))"
                                    : OrbitFormat.diskBytes(summary.totalBytes),
                                color: colorFor(summary.category)
                            )
                        }
                    let scannedTotal = Double(result.uniqueTotalBytes)

                    OrbitCard {
                        VStack(alignment: .leading, spacing: OrbitTheme.Spacing.standard) {
                            HStack {
                                Label("Analyzed categories", systemImage: "chart.bar.fill")
                                    .font(OrbitTypography.cardTitle)
                                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                                Spacer()
                                if result.skippedRestrictedCount > 0 {
                                    Text("\(OrbitFormat.count(result.skippedRestrictedCount, singular: "restricted folder")) skipped safely")
                                        .font(OrbitTypography.caption)
                                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                        .monospacedDigit()
                                }
                            }
                            OrbitSegmentedBar(segments: segments, total: max(scannedTotal, 1), barHeight: 12)

                            HStack(spacing: 8) {
                                categoryPill(label: "All", category: nil)
                                ForEach(DiskCategory.allCases) { cat in
                                    categoryPill(label: cat.rawValue, category: cat)
                                }
                            }
                        }
                    }

                    // Search & item list
                    OrbitGroupedSection {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 10) {
                                HStack(spacing: 8) {
                                    Image(systemName: "magnifyingglass").foregroundStyle(OrbitColors.secondaryInk(scheme))
                                    TextField("Search filename or path", text: $query)
                                        .textFieldStyle(.plain)
                                        .font(OrbitTypography.body)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(OrbitColors.subtleWell(scheme), in: Capsule())
                                .overlay {
                                    Capsule().strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
                                }

                                OrbitSegmentedPills(
                                    selection: $sortBySize,
                                    options: [(true, "Largest"), (false, "Name")]
                                )
                            }
                            .padding(14)

                            OrbitRowDivider()

                            if filteredItems.isEmpty {
                                OrbitEmptyState(
                                    symbol: "folder",
                                    title: "No items match this filter",
                                    message: "Try another category or clear the search query."
                                )
                                .padding(14)
                            } else {
                                LazyVStack(spacing: 0) {
                                    ForEach(Array(filteredItems.prefix(80).enumerated()), id: \.element.id) { index, item in
                                        if index > 0 { OrbitRowDivider() }
                                        DiskItemRow(item: item) {
                                            pendingTrash = item
                                        }
                                    }
                                }
                            }
                        }
                    }
                } else if !model.isScanningDisk {
                    OrbitEmptyState(
                        symbol: "internaldrive",
                        title: "Ready to analyze your storage",
                        message: "Orbit inspects Applications, Downloads, Documents, Caches, Temporary files, and large files (≥100 MB) without following symlinks or demanding Full Disk Access.",
                        actionTitle: "Scan Storage"
                    ) {
                        model.startDiskScan()
                    }
                }

                DeveloperCachesSection()
            }
            .padding(OrbitTheme.Spacing.page)
        }
        .onAppear {
            if model.devCacheResult == nil && !model.isScanningDevCaches {
                model.scanDeveloperCaches()
            }
        }
        .confirmationDialog(
            pendingTrash.map { "Move “\($0.name)” to Trash?" } ?? "",
            isPresented: Binding(get: { pendingTrash != nil }, set: { if !$0 { pendingTrash = nil } }),
            titleVisibility: .visible
        ) {
            if let item = pendingTrash {
                Button("Move to Trash", role: .destructive) {
                    model.moveDiskItemToTrash(item)
                    pendingTrash = nil
                }
                Button("Cancel", role: .cancel) {
                    pendingTrash = nil
                }
            }
        } message: {
            if let item = pendingTrash {
                Text("\(item.path)\n(\(OrbitFormat.diskBytes(item.sizeBytes))) will be moved to Trash so you can recover it anytime.")
            }
        }
        .alert(
            "Storage action blocked",
            isPresented: Binding(get: { model.lastError != nil }, set: { if !$0 { model.lastError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.lastError ?? "")
        }
    }

    private func categoryPill(label: String, category: DiskCategory?) -> some View {
        let active = selectedCategory == category
        return Button {
            selectedCategory = category
        } label: {
            Text(label)
                .font(OrbitTypography.captionMedium)
                .foregroundStyle(active ? OrbitColors.onInkPill(scheme) : OrbitColors.secondaryInk(scheme))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(active ? OrbitColors.inkPill(scheme) : OrbitColors.subtleWell(scheme), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func colorFor(_ category: DiskCategory) -> Color {
        switch category {
        case .applications: OrbitColors.signal(scheme)
        case .downloads: OrbitColors.accent(scheme)
        case .documents: OrbitColors.memoryWired(scheme)
        case .caches: OrbitColors.warning(scheme)
        case .temporary: OrbitColors.danger(scheme)
        case .largeFiles: OrbitColors.secondaryInk(scheme)
        }
    }
}

private struct DiskItemRow: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isHovering = false
    let item: DiskItemRecord
    let onTrash: () -> Void

    private var canTrash: Bool {
        item.category.allowsDirectTrash
            && DiskCleanupValidator.isSafeToTrash(path: item.path, allowedRoots: DiskCleanupValidator.defaultAllowedRoots())
    }

    var body: some View {
        HStack(spacing: OrbitTheme.Icon.rowGap) {
            OrbitRowIcon(
                systemName: item.isDirectory ? "folder.fill" : "doc.fill",
                tint: OrbitColors.signal(scheme),
                pointSize: 13.5,
                slotWidth: 18
            )

            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(OrbitTypography.subheadline.weight(.medium))
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .lineLimit(1)
                Text(item.path)
                    .font(OrbitTypography.caption)
                    .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            OrbitPill(title: item.category.rawValue, tint: OrbitColors.secondaryInk(scheme))

            Text(item.isPartialSize ? "≥ \(OrbitFormat.diskBytes(item.sizeBytes))" : OrbitFormat.diskBytes(item.sizeBytes))
                .font(OrbitTypography.monoValue)
                .foregroundStyle(OrbitColors.primaryInk(scheme))
                .monospacedDigit()
                .frame(width: 84, alignment: .trailing)

            HStack(spacing: 2) {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
                } label: {
                    Image(systemName: "magnifyingglass.circle")
                        .font(.system(size: OrbitIconScale.regular))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                .help("Reveal in Finder")
                .accessibilityLabel("Reveal \(item.name) in Finder")

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(item.path, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: OrbitIconScale.regular))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                .help("Copy path")
                .accessibilityLabel("Copy path for \(item.name)")

                if canTrash {
                    Button(action: onTrash) {
                        Image(systemName: "trash")
                            .font(.system(size: OrbitIconScale.regular))
                            .foregroundStyle(OrbitColors.danger(scheme))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .help("Move to Trash (asks confirmation)")
                    .accessibilityLabel("Move \(item.name) to Trash")
                }
            }
            .frame(width: 78, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(isHovering ? OrbitColors.subtleWell(scheme).opacity(0.6) : Color.clear)
        .onHover { isHovering = $0 }
    }
}
