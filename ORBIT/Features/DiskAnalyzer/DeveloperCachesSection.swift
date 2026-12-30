import AppKit
import OrbitCore
import SwiftUI

struct DeveloperCachesSection: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage(OrbitPreferenceKey.motionPreference) private var motionPreference = OrbitMotionPreference.system.rawValue
    @AppStorage(OrbitPreferenceKey.animationSpeed) private var animationSpeed = OrbitAnimationSpeed.regular.rawValue

    @State private var expandedKinds: Set<DeveloperCacheKind> = []
    @State private var selectedPaths: Set<String> = []
    @State private var showTrashConfirm = false
    @State private var copiedCommand: String?

    private var motionAnimation: Animation? {
        OrbitMotion.resolve(
            systemReduceMotion: systemReduceMotion,
            preferenceRaw: motionPreference,
            speedRaw: animationSpeed,
            kind: .quick
        )
    }

    private var selectedItemsByKind: [DeveloperCacheKind: [DeveloperCacheChild]] {
        guard let caches = model.devCacheResult?.caches else { return [:] }
        var map: [DeveloperCacheKind: [DeveloperCacheChild]] = [:]
        for summary in caches where summary.status == .ready && !summary.isToolRunning {
            let chosen = summary.selectableChildren.filter { selectedPaths.contains($0.path) }
            if !chosen.isEmpty {
                map[summary.kind] = chosen
            }
        }
        return map
    }

    private var selectedFlatItems: [DeveloperCacheChild] {
        DeveloperCacheKind.allCases.flatMap { selectedItemsByKind[$0] ?? [] }
    }

    private var selectedTotalBytes: UInt64 {
        selectedFlatItems.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
    }

    private var confirmationMessage: String {
        let items = selectedFlatItems
        let maxListed = 20
        var lines = items.prefix(maxListed).map { "• \($0.name) (\(OrbitFormat.diskBytes($0.sizeBytes)))" }
        if items.count > maxListed {
            lines.append("• …and \(items.count - maxListed) more")
        }
        lines.append("")
        lines.append("Total: \(OrbitFormat.diskBytes(selectedTotalBytes)). Items will be moved to Trash. Empty Trash to reclaim space.")
        lines.append("")
        lines.append(DeveloperCacheCopy.closeToolsWarning)
        return lines.joined(separator: "\n")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OrbitTheme.Spacing.tight) {
            // Section header
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Developer Caches", systemImage: "wrench.and.screwdriver.fill")
                        .font(OrbitTypography.section)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                    Text("Allow-listed direct children only · nothing selected by default · recoverable Trash")
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                }
                Spacer()

                if !selectedFlatItems.isEmpty {
                    Button {
                        showTrashConfirm = true
                    } label: {
                        Label(
                            "Move \(selectedFlatItems.count) to Trash (\(OrbitFormat.diskBytes(selectedTotalBytes)))",
                            systemImage: "trash"
                        )
                    }
                    .buttonStyle(OrbitDestructiveButtonStyle())
                    .accessibilityLabel("Move \(selectedFlatItems.count) selected cache items to Trash")
                }

                if model.isScanningDevCaches {
                    Button("Cancel") {
                        model.cancelDeveloperCacheScan()
                    }
                    .buttonStyle(OrbitSecondaryButtonStyle())
                } else {
                    Button {
                        selectedPaths.removeAll()
                        model.scanDeveloperCaches()
                    } label: {
                        Label(model.devCacheResult == nil ? "Scan Caches" : "Rescan", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(OrbitSecondaryButtonStyle())
                }
            }

            // Honest Trash confirmation banner (never claims space was freed)
            if let notice = model.devCacheNotice {
                OrbitCard(variant: .subtle, padding: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: OrbitIconScale.regular))
                            .foregroundStyle(OrbitColors.accent(scheme))
                        Text(notice)
                            .font(OrbitTypography.body)
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                        Spacer()
                        Button {
                            model.devCacheNotice = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: OrbitIconScale.small, weight: .semibold))
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .accessibilityLabel("Dismiss cache notice")
                    }
                }
            }

            // Error / blocked banner
            if let error = model.devCacheError {
                OrbitCard(variant: .subtle, padding: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: OrbitIconScale.regular))
                                .foregroundStyle(OrbitColors.warning(scheme))
                            Text(error)
                                .font(OrbitTypography.body)
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            Button {
                                model.devCacheError = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: OrbitIconScale.small, weight: .semibold))
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            .accessibilityLabel("Dismiss cache error")
                        }
                        if !model.lastDevCacheCleanupFailures.isEmpty {
                            ForEach(model.lastDevCacheCleanupFailures.prefix(5)) { failure in
                                Text("• \(failure.name): \(failure.reason)")
                                    .font(OrbitTypography.caption)
                                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            }
                        }
                    }
                }
            }

            // Loading / Empty / Cache Cards
            if model.isScanningDevCaches && model.devCacheResult == nil {
                OrbitCard(padding: 16) {
                    HStack(spacing: 12) {
                        ProgressView().controlSize(.small)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Scanning developer caches…")
                                .font(OrbitTypography.bodyMedium)
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                            Text("Checking Xcode DerivedData, npm Cache, Homebrew Cache, and Docker disk image.")
                                .font(OrbitTypography.caption)
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        }
                        Spacer()
                    }
                }
            } else if let result = model.devCacheResult {
                let allMissing = result.caches.allSatisfy { $0.status == .missing }
                if allMissing {
                    OrbitCard(padding: 14) {
                        OrbitEmptyState(
                            symbol: "shippingbox",
                            title: "No supported developer caches found",
                            message: "Checked Xcode DerivedData, npm Cache, and Homebrew Cache at their default locations."
                        )
                    }
                } else {
                    OrbitGroupedSection {
                        VStack(spacing: 0) {
                            ForEach(Array(result.caches.enumerated()), id: \.element.id) { index, summary in
                                if index > 0 { OrbitRowDivider() }
                                cacheRow(summary)
                            }
                        }
                    }
                }

                // Read-only Docker card
                dockerCard(result.docker)
            } else {
                OrbitCard(padding: 16) {
                    OrbitEmptyState(
                        symbol: "wrench.and.screwdriver",
                        title: "Inspect developer caches safely",
                        message: "Scan Xcode DerivedData, npm Cache, Homebrew Cache, and read-only Docker disk usage.",
                        actionTitle: "Scan Caches"
                    ) {
                        model.scanDeveloperCaches()
                    }
                }
            }
        }
        .confirmationDialog(
            "Move \(selectedFlatItems.count) selected \(selectedFlatItems.count == 1 ? "item" : "items") to Trash?",
            isPresented: $showTrashConfirm,
            titleVisibility: .visible
        ) {
            Button("Move to Trash", role: .destructive) {
                let payload = selectedItemsByKind
                selectedPaths.removeAll()
                model.trashDeveloperCacheItems(payload)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(confirmationMessage)
        }
        .onChange(of: model.devCacheResult?.completedAt) { _, _ in
            // Drop stale selections whenever a fresh scan completes.
            guard let caches = model.devCacheResult?.caches else {
                selectedPaths.removeAll()
                return
            }
            let validPaths = Set(caches.flatMap { $0.selectableChildren.map(\.path) })
            selectedPaths = selectedPaths.intersection(validPaths)
        }
    }

    @ViewBuilder
    private func cacheRow(_ summary: DeveloperCacheSummary) -> some View {
        let isExpanded = expandedKinds.contains(summary.kind)
        let selectable = summary.selectableChildren
        let selectedInCache = selectable.filter { selectedPaths.contains($0.path) }.count
        let allSelected = !selectable.isEmpty && selectedInCache == selectable.count

        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(motionAnimation) {
                    if isExpanded {
                        expandedKinds.remove(summary.kind)
                    } else {
                        expandedKinds.insert(summary.kind)
                    }
                }
            } label: {
                HStack(spacing: OrbitTheme.Icon.rowGap) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: OrbitIconScale.small, weight: .semibold))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .frame(width: 14)

                    OrbitRowIcon(
                        systemName: summary.kind.symbol,
                        tint: statusTint(summary),
                        pointSize: 13.5,
                        slotWidth: 18
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(summary.kind.title)
                                .font(OrbitTypography.bodyMedium)
                                .foregroundStyle(OrbitColors.primaryInk(scheme))

                            if summary.status.isUnsupported {
                                OrbitPill(title: "Unsupported", tint: OrbitColors.warning(scheme))
                            } else if summary.isToolRunning {
                                OrbitPill(title: "Running", tint: OrbitColors.warning(scheme))
                            } else if selectedInCache > 0 {
                                OrbitPill(title: "\(selectedInCache) selected", tint: OrbitColors.primaryIndigo(scheme))
                            }
                        }

                        Text(summary.status.isUnsupported ? DeveloperCacheCopy.unsupportedSymlinkMessage : summary.rootPath)
                            .font(OrbitTypography.caption)
                            .foregroundStyle(summary.status.isUnsupported ? OrbitColors.warning(scheme) : OrbitColors.tertiaryInk(scheme))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    trailingStatusText(summary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(summary.kind.title), \(isExpanded ? "expanded" : "collapsed")")

            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    Text(summary.kind.effectDescription)
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .fixedSize(horizontal: false, vertical: true)

                    if let runningReason = summary.runningToolReason {
                        HStack(spacing: 8) {
                            Image(systemName: "hand.raised.fill")
                                .font(.system(size: OrbitIconScale.small))
                                .foregroundStyle(OrbitColors.warning(scheme))
                            Text(runningReason)
                                .font(OrbitTypography.captionMedium)
                                .foregroundStyle(OrbitColors.warning(scheme))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    switch summary.status {
                    case let .unsupportedSymlink(path):
                        unsupportedNote(detail: "Detected symbolic link at: \(path)")
                    case let .unsupportedCustomLocation(configuredPath):
                        unsupportedNote(detail: "Configured custom path: \(configuredPath)")
                    case .missing:
                        Text("Folder not found at the default location.")
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                    case let .unreadable(reason):
                        Text("Cannot read folder: \(reason)")
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.danger(scheme))
                    case .ready:
                        let regularItems = summary.nonSymlinkChildren
                        let symlinkCount = summary.symlinkChildren.count
                        let brokenCount = summary.brokenSymlinkCount

                        if regularItems.isEmpty {
                            Text("No removable items found in this cache.")
                                .font(OrbitTypography.caption)
                                .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        } else {
                            HStack {
                                Text("\(regularItems.count) removable \(regularItems.count == 1 ? "item" : "items")")
                                    .font(OrbitTypography.caption)
                                    .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                    .monospacedDigit()
                                Spacer()
                                Button(allSelected ? "Clear selection" : "Select all") {
                                    if allSelected {
                                        for child in selectable {
                                            selectedPaths.remove(child.path)
                                        }
                                    } else {
                                        for child in selectable {
                                            selectedPaths.insert(child.path)
                                        }
                                    }
                                }
                                .buttonStyle(OrbitSecondaryButtonStyle())
                                .disabled(selectable.isEmpty)
                                .accessibilityLabel("\(allSelected ? "Clear selection" : "Select all") in \(summary.kind.title)")
                            }

                            VStack(spacing: 0) {
                                ForEach(Array(regularItems.enumerated()), id: \.element.id) { idx, child in
                                    if idx > 0 { OrbitRowDivider() }
                                    childRow(child, disabled: summary.isToolRunning)
                                }
                            }
                            .background(OrbitColors.subtleWell(scheme).opacity(0.45), in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.small, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: OrbitTheme.Radius.small, style: .continuous)
                                    .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
                            }
                        }

                        if symlinkCount > 0 {
                            let labelPrefix = summary.kind == .homebrewCache ? "Homebrew " : ""
                            let noun = symlinkCount == 1 ? "shortcut" : "shortcuts"
                            let brokenSuffix = brokenCount > 0 ? " · \(brokenCount) broken" : ""
                            HStack(spacing: 6) {
                                Image(systemName: "link")
                                    .font(.system(size: OrbitIconScale.small))
                                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                Text("\(symlinkCount) \(labelPrefix)\(noun) (not removable here\(brokenSuffix))")
                                    .font(OrbitTypography.caption)
                                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                    .monospacedDigit()
                            }
                            .padding(.top, regularItems.isEmpty ? 2 : 4)
                            .accessibilityLabel("\(symlinkCount) \(labelPrefix)\(noun), not removable here\(brokenCount > 0 ? ", \(brokenCount) broken" : "")")
                        }
                    }
                }
                .padding(.horizontal, 38)
                .padding(.bottom, 12)
            }
        }
    }

    @ViewBuilder
    private func unsupportedNote(detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(DeveloperCacheCopy.unsupportedSymlinkMessage)
                .font(OrbitTypography.captionMedium)
                .foregroundStyle(OrbitColors.warning(scheme))
            Text(detail)
                .font(OrbitTypography.caption)
                .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                .lineLimit(2)
                .truncationMode(.middle)
        }
    }

    @ViewBuilder
    private func trailingStatusText(_ summary: DeveloperCacheSummary) -> some View {
        switch summary.status {
        case .ready:
            let sizeText = summary.isPartial
                ? "at least \(OrbitFormat.diskBytes(summary.totalBytes))"
                : OrbitFormat.diskBytes(summary.totalBytes)
            Text(sizeText)
                .font(OrbitTypography.monoValue)
                .foregroundStyle(OrbitColors.primaryInk(scheme))
                .monospacedDigit()
        case .missing:
            Text("Not found")
                .font(OrbitTypography.caption)
                .foregroundStyle(OrbitColors.tertiaryInk(scheme))
        case .unsupportedSymlink, .unsupportedCustomLocation:
            Text("Unsupported")
                .font(OrbitTypography.captionMedium)
                .foregroundStyle(OrbitColors.warning(scheme))
        case .unreadable:
            Text("Unreadable")
                .font(OrbitTypography.captionMedium)
                .foregroundStyle(OrbitColors.danger(scheme))
        }
    }

    private func statusTint(_ summary: DeveloperCacheSummary) -> Color {
        if summary.status.isUnsupported || summary.isToolRunning {
            return OrbitColors.warning(scheme)
        }
        if case .unreadable = summary.status {
            return OrbitColors.danger(scheme)
        }
        return OrbitColors.signal(scheme)
    }

    private func childRow(_ child: DeveloperCacheChild, disabled: Bool) -> some View {
        let isSelected = selectedPaths.contains(child.path)
        return Button {
            guard !disabled else { return }
            if isSelected {
                selectedPaths.remove(child.path)
            } else {
                selectedPaths.insert(child.path)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: OrbitIconScale.regular))
                    .foregroundStyle(disabled ? OrbitColors.tertiaryInk(scheme) : (isSelected ? OrbitColors.primaryIndigo(scheme) : OrbitColors.secondaryInk(scheme)))
                    .frame(width: 18)

                Image(systemName: child.isSymlink ? "link" : (child.isDirectory ? "folder.fill" : "doc.fill"))
                    .font(.system(size: OrbitIconScale.small))
                    .foregroundStyle(child.isSymlink ? OrbitColors.warning(scheme) : OrbitColors.secondaryInk(scheme))
                    .frame(width: 16)

                VStack(alignment: .leading, spacing: 1) {
                    Text(child.name)
                        .font(OrbitTypography.subheadline)
                        .foregroundStyle(disabled ? OrbitColors.secondaryInk(scheme) : OrbitColors.primaryInk(scheme))
                        .lineLimit(1)
                    if child.isSymlink {
                        Text("Symlink · not selectable")
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.warning(scheme))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !child.isSymlink {
                    Text(child.isPartialSize ? "at least \(OrbitFormat.diskBytes(child.sizeBytes))" : OrbitFormat.diskBytes(child.sizeBytes))
                        .font(OrbitTypography.monoValue)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel("\(child.name), \(isSelected ? "selected" : "not selected")")
    }

    private func dockerCard(_ docker: DockerDiskInfo) -> some View {
        OrbitCard(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    OrbitRowIcon(
                        systemName: "shippingbox.circle.fill",
                        tint: OrbitColors.secondaryInk(scheme),
                        pointSize: 15,
                        slotWidth: 20
                    )
                    Text("Docker Disk Usage")
                        .font(OrbitTypography.cardTitle)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                    OrbitPill(title: "Read-only", tint: OrbitColors.secondaryInk(scheme))
                    Spacer()
                    if docker.found {
                        Text(OrbitFormat.diskBytes(docker.sizeBytes))
                            .font(OrbitTypography.monoValue)
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                            .monospacedDigit()
                    } else if docker.isUnsupportedSymlink {
                        Text("Unsupported symlink")
                            .font(OrbitTypography.captionMedium)
                            .foregroundStyle(OrbitColors.warning(scheme))
                    } else {
                        Text("Not found")
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                    }
                }

                if docker.isUnsupportedSymlink {
                    Text("Docker disk image path contains a symbolic link and isn't supported for inspection.")
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.warning(scheme))
                } else {
                    Text("Orbit does not modify or delete Docker images. Inspect usage in Terminal:")
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))

                    commandRow(DeveloperCacheCopy.dockerMainCommand, label: "Main command to inspect usage")

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: OrbitIconScale.small))
                                .foregroundStyle(OrbitColors.danger(scheme))
                            Text(DeveloperCacheCopy.dockerPruneWarning)
                                .font(OrbitTypography.caption)
                                .foregroundStyle(OrbitColors.danger(scheme))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        commandRow(DeveloperCacheCopy.dockerPruneCommand, label: "Destructive Docker prune command")
                    }
                    .padding(10)
                    .background(OrbitColors.danger(scheme).opacity(scheme == .dark ? 0.12 : 0.08), in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.small, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: OrbitTheme.Radius.small, style: .continuous)
                            .strokeBorder(OrbitColors.danger(scheme).opacity(0.25), lineWidth: 1)
                    }
                }
            }
        }
    }

    private func commandRow(_ command: String, label: String) -> some View {
        HStack(spacing: 8) {
            Text(command)
                .font(OrbitTypography.mono)
                .foregroundStyle(OrbitColors.primaryInk(scheme))
                .textSelection(.enabled)
            Spacer()
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
                copiedCommand = command
            } label: {
                Label(copiedCommand == command ? "Copied" : "Copy", systemImage: copiedCommand == command ? "checkmark" : "doc.on.doc")
                    .font(OrbitTypography.captionMedium)
            }
            .buttonStyle(OrbitSecondaryButtonStyle())
            .accessibilityLabel("Copy \(label)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.chip, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: OrbitTheme.Radius.chip, style: .continuous)
                .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
        }
    }
}
