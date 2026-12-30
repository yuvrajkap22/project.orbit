import SwiftUI
import AppKit
import OrbitCore

/// Orbit Bento floating Window Switcher HUD (`html/OrbitWindowSwitcherHUD.html`).
/// - Flat crisp solid surface (`#FFFFFF` light / `#171A22` dark, `24pt` continuous radius, `1pt` hairline) — zero blur/glassmorphism.
/// - Live `ScreenCaptureKit` window thumbnails displayed inside rounded `12pt` bento preview frames with app icon badge & `⌘1…⌘9` shortcuts.
/// - Selected card uses `primary-tint` (`#EEEBFF`) fill + `2pt` `primary` (`#5842F4`) border.
/// - Non-focusable search capsule while browsing so AppKit never auto-pins the overlay open (`⌥S` activates search).
struct SwitcherOverlayView: View {
    @ObservedObject var controller: SwitcherOverlayController
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage(OrbitPreferenceKey.appearance) private var appearance = OrbitAppearanceMode.system.rawValue
    @AppStorage(OrbitPreferenceKey.motionPreference) private var motionPreference = OrbitMotionPreference.system.rawValue
    @AppStorage(OrbitPreferenceKey.animationSpeed) private var animationSpeedRaw = OrbitAnimationSpeed.regular.rawValue
    @FocusState private var searchFocused: Bool

    private var config: WindowSwitcherConfiguration { controller.config }
    private var speedScale: Double {
        OrbitAnimationSpeed.from(storedValue: animationSpeedRaw).durationScale
    }
    private var reduceMotion: Bool {
        systemReduceMotion
            || OrbitMotionPreference.from(storedValue: motionPreference) == .reduced
            || speedScale == 0
    }

    private var microAnimation: Animation {
        .timingCurve(0.22, 1, 0.36, 1, duration: max(0.08, 0.15 * speedScale))
    }

    private var exitAnimation: Animation {
        reduceMotion
            ? .linear(duration: 0.04)
            : .timingCurve(0.22, 1, 0.36, 1, duration: max(0.05, 0.085 * speedScale))
    }

    var body: some View {
        VStack(spacing: 10) {
            if controller.isSearching || !controller.query.isEmpty {
                floatingSearchBar
            }

            // Main Bento Switcher Dock — hugs content tightly with uniform 12pt padding (zero blank side gutters!)
            VStack(spacing: 10) {
                if controller.itemCount == 0 {
                    emptyState
                } else {
                    switch config.layout {
                    case .compactList:
                        compactListContent
                    case .horizontalStrip:
                        horizontalGridContent
                    case .grid:
                        multiRowGridContent
                    }
                }

                // Minimal Keyboard Hints Footer aligned edge-to-edge with cards
                HStack(spacing: 14) {
                    HStack(spacing: 14) {
                        hintItem("⌥Tab", "Cycle")
                        hintItem("⌥Q", controller.activeMode == .applications ? "Quit" : "Close")
                        Button {
                            controller.beginSearch()
                        } label: {
                            hintItem("⌥S", "Search")
                        }
                        .buttonStyle(.plain)
                        hintItem("↵", "Focus")
                        hintItem("Esc", "Close")
                    }

                    Spacer(minLength: 16)

                    Button {
                        controller.switchMode(to: controller.activeMode == .applications ? .windows : .applications)
                    } label: {
                        Text(controller.activeMode == .applications ? "Apps" : "Windows")
                            .font(OrbitTypography.caption.weight(.semibold))
                            .foregroundStyle(OrbitColors.onInkPill(scheme))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 3.5)
                            .background(OrbitColors.inkPill(scheme), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Toggle Applications / Windows mode (⌘M)")
                }
                .padding(.horizontal, 4)
                .padding(.top, 9)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(OrbitColors.hairline(scheme))
                        .frame(height: 1)
                }
            }
            .padding(12)
            .frame(width: dockContentWidth)
            .background(
                OrbitColors.cardSurface(scheme),
                in: RoundedRectangle(cornerRadius: 28, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
            }
        }
        .padding(12)
        .fixedSize(horizontal: true, vertical: true)
        .opacity(controller.isExiting ? 0 : (controller.overlayPresented || reduceMotion ? 1 : 0))
        .scaleEffect(
            reduceMotion
                ? 1.0
                : (controller.isExiting ? 0.975 : (controller.overlayPresented ? 1.0 : 0.965))
        )
        .animation(controller.isExiting ? exitAnimation : (reduceMotion ? nil : microAnimation), value: controller.isExiting)
        .animation(reduceMotion ? nil : microAnimation, value: controller.overlayPresented)
        .preferredColorScheme(OrbitAppearanceMode.from(storedValue: appearance).preferredColorScheme)
        .onChange(of: controller.focusSearchToken) { _, _ in
            Task { @MainActor in
                await Task.yield()
                searchFocused = true
            }
        }
        .onChange(of: controller.isSearching) { _, searching in
            if !searching { searchFocused = false }
        }
    }

    // MARK: - Exact Content-Hugging Dock Width (always shows up to 5 full cards side-by-side)

    private var stripCardWidth: CGFloat { 180 }
    private var stripSpacing: CGFloat { 10 }
    private var stripVisibleCount: Int { max(1, min(controller.itemCount, 5)) }
    private var stripViewportWidth: CGFloat {
        CGFloat(stripVisibleCount) * stripCardWidth + CGFloat(max(0, stripVisibleCount - 1)) * stripSpacing + 4
    }

    private var gridCardWidth: CGFloat { 180 }
    private var gridVisibleCols: Int { max(1, min(controller.itemCount, 5)) }
    private var gridViewportWidth: CGFloat {
        CGFloat(gridVisibleCols) * gridCardWidth + CGFloat(max(0, gridVisibleCols - 1)) * 10 + 4
    }

    private var listRowWidth: CGFloat { max(440, config.listWidth.points + 60) }

    private var dockContentWidth: CGFloat {
        guard controller.itemCount > 0 else { return 444 }
        switch config.layout {
        case .horizontalStrip:
            return stripViewportWidth + 24
        case .grid:
            return gridViewportWidth + 24
        case .compactList:
            return listRowWidth + 28
        }
    }

    // MARK: - Layouts

    private var horizontalGridContent: some View {
        let cardW = stripCardWidth
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: stripSpacing) {
                    ForEach(0..<controller.itemCount, id: \.self) { index in
                        bentoCard(index: index, width: cardW, previewHeight: 108)
                            .id(index)
                    }
                }
                .padding(.vertical, 2)
                .padding(.horizontal, 2)
            }
            .frame(width: stripViewportWidth)
            .onChange(of: controller.keyboardSelectionToken) { _, _ in
                let idx = controller.selectedIndex
                if reduceMotion { proxy.scrollTo(idx, anchor: .center) }
                else { withAnimation(microAnimation) { proxy.scrollTo(idx, anchor: .center) } }
            }
        }
    }

    private var multiRowGridContent: some View {
        let cardW = gridCardWidth
        let rows = max(1, Int(ceil(Double(controller.itemCount) / Double(gridVisibleCols))))
        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(cardW), spacing: 10), count: gridVisibleCols),
                    spacing: 10
                ) {
                    ForEach(0..<controller.itemCount, id: \.self) { index in
                        bentoCard(index: index, width: cardW, previewHeight: 104)
                            .id(index)
                    }
                }
                .padding(2)
            }
            .frame(width: gridViewportWidth, height: min(392, CGFloat(rows) * 186 + CGFloat(max(0, rows - 1)) * 10 + 4))
            .onChange(of: controller.keyboardSelectionToken) { _, _ in
                let idx = controller.selectedIndex
                if reduceMotion { proxy.scrollTo(idx, anchor: .center) }
                else { withAnimation(microAnimation) { proxy.scrollTo(idx, anchor: .center) } }
            }
        }
    }

    private var compactListContent: some View {
        let rowW = listRowWidth
        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 6) {
                    ForEach(0..<controller.itemCount, id: \.self) { index in
                        listCard(index: index, width: rowW)
                            .id(index)
                    }
                }
                .padding(2)
            }
            .frame(width: rowW + 4, height: min(420, CGFloat(max(1, controller.itemCount)) * 66 + 4))
            .onChange(of: controller.keyboardSelectionToken) { _, _ in
                let idx = controller.selectedIndex
                if reduceMotion { proxy.scrollTo(idx, anchor: .center) }
                else { withAnimation(microAnimation) { proxy.scrollTo(idx, anchor: .center) } }
            }
        }
    }

    // MARK: - Card Builders

    @ViewBuilder
    private func bentoCard(index: Int, width: CGFloat, previewHeight: CGFloat) -> some View {
        let isSelected = index == controller.selectedIndex
        let shortcut = index < 9 ? "⌘\(index + 1)" : nil

        if controller.activeMode == .applications {
            let app = controller.filteredApps[index]
            let count = controller.windowCount(for: app)
            let stats = controller.resourceStats(for: app.id)
            BentoSwitcherTile(
                icon: app.icon,
                title: app.name,
                subtitle: count > 0 ? OrbitFormat.count(count, singular: "window") : (app.isHidden ? "Hidden" : "Running"),
                thumbnail: controller.primaryThumbnail(for: app),
                shortcut: shortcut,
                memoryText: stats.map { OrbitFormat.memoryBytes($0.memoryBytes) },
                cpuText: stats.map { String(format: "%.1f%%", $0.cpuPercent) },
                isSelected: isSelected,
                width: width,
                previewHeight: previewHeight,
                onHoverSelect: { controller.selectIndexFromHover(index) }
            ) {
                controller.selectAndCommit(index: index)
            }
        } else {
            let win = controller.filteredWindows[index]
            let stats = controller.resourceStats(for: win.descriptor.pid)
            BentoSwitcherTile(
                icon: win.appIcon,
                title: win.descriptor.displayTitle,
                subtitle: win.descriptor.appName,
                thumbnail: controller.shouldShowThumbnails ? controller.thumbnails[win.id] : nil,
                shortcut: shortcut,
                memoryText: stats.map { OrbitFormat.memoryBytes($0.memoryBytes) },
                cpuText: stats.map { String(format: "%.1f%%", $0.cpuPercent) },
                isSelected: isSelected,
                width: width,
                previewHeight: previewHeight,
                onHoverSelect: { controller.selectIndexFromHover(index) }
            ) {
                controller.selectAndCommit(index: index)
            }
        }
    }

    @ViewBuilder
    private func listCard(index: Int, width: CGFloat) -> some View {
        let isSelected = index == controller.selectedIndex
        let shortcut = index < 9 ? "⌘\(index + 1)" : nil

        if controller.activeMode == .applications {
            let app = controller.filteredApps[index]
            let count = controller.windowCount(for: app)
            let stats = controller.resourceStats(for: app.id)
            BentoSwitcherListRow(
                icon: app.icon,
                title: app.name,
                subtitle: count > 0 ? OrbitFormat.count(count, singular: "window") : (app.isHidden ? "Hidden" : "Running"),
                thumbnail: controller.primaryThumbnail(for: app),
                shortcut: shortcut,
                memoryText: stats.map { OrbitFormat.memoryBytes($0.memoryBytes) },
                cpuText: stats.map { String(format: "%.1f%%", $0.cpuPercent) },
                isSelected: isSelected,
                onHoverSelect: { controller.selectIndexFromHover(index) }
            ) {
                controller.selectAndCommit(index: index)
            }
        } else {
            let win = controller.filteredWindows[index]
            let stats = controller.resourceStats(for: win.descriptor.pid)
            BentoSwitcherListRow(
                icon: win.appIcon,
                title: win.descriptor.displayTitle,
                subtitle: win.descriptor.appName,
                thumbnail: controller.shouldShowThumbnails ? controller.thumbnails[win.id] : nil,
                shortcut: shortcut,
                memoryText: stats.map { OrbitFormat.memoryBytes($0.memoryBytes) },
                cpuText: stats.map { String(format: "%.1f%%", $0.cpuPercent) },
                isSelected: isSelected,
                onHoverSelect: { controller.selectIndexFromHover(index) }
            ) {
                controller.selectAndCommit(index: index)
            }
        }
    }

    // MARK: - Search & Empty

    private var floatingSearchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: OrbitIconScale.regular, weight: .medium))
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
            TextField(
                controller.activeMode == .applications ? "Search running apps…" : "Search open windows…",
                text: Binding(
                    get: { controller.query },
                    set: { controller.updateQuery($0) }
                )
            )
            .textFieldStyle(.plain)
            .font(OrbitTypography.body)
            .focused($searchFocused)

            if !controller.query.isEmpty {
                Button {
                    controller.updateQuery("")
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .frame(width: 360, height: 38)
        .background(OrbitColors.cardSurface(scheme), in: Capsule())
        .overlay {
            Capsule().strokeBorder(OrbitColors.primaryIndigo(scheme), lineWidth: 1)
        }
    }

    private var emptyState: some View {
        HStack(spacing: 10) {
            Image(systemName: controller.activeMode == .applications ? "app.dashed" : "macwindow")
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
            Text(controller.query.isEmpty
                 ? "No open \(controller.activeMode.rawValue.lowercased())"
                 : "No matches for “\(controller.query)”")
                .font(OrbitTypography.body.weight(.medium))
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
        }
        .frame(width: 420, height: 84)
    }

    private func hintItem(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(OrbitTypography.mono.weight(.semibold))
                .foregroundStyle(OrbitColors.primaryInk(scheme))
            Text(label)
                .font(OrbitTypography.mono)
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
        }
    }
}

/// Bento switcher tile card matching `html/OrbitWindowSwitcherHUD.html`.
private struct BentoSwitcherTile: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isHovering = false
    let icon: NSImage?
    let title: String
    let subtitle: String
    let thumbnail: NSImage?
    let shortcut: String?
    let memoryText: String?
    let cpuText: String?
    let isSelected: Bool
    let width: CGFloat
    let previewHeight: CGFloat
    let onHoverSelect: () -> Void
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                // Live window thumbnail preview well
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(thumbnail == nil ? OrbitColors.cardSurface(scheme).opacity(0.65) : OrbitColors.cardSurface(scheme))

                    if let thumbnail {
                        Image(nsImage: thumbnail)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: width - 20, height: previewHeight)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else if let icon {
                        Image(nsImage: icon)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 48, height: 48)
                    } else {
                        Image(systemName: "macwindow")
                            .font(.system(size: OrbitIconScale.hero, weight: .light))
                            .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                    }

                    // Top-right shortcut pill (`⌘1…⌘9`)
                    if let shortcut {
                        VStack {
                            HStack {
                                Spacer()
                                Text(shortcut)
                                    .font(OrbitTypography.mono.weight(.semibold))
                                    .foregroundStyle(isSelected ? OrbitColors.primaryIndigo(scheme) : OrbitColors.secondaryInk(scheme))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        isSelected ? OrbitColors.primaryTint(scheme) : OrbitColors.subtleWell(scheme).opacity(0.95),
                                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    )
                            }
                            Spacer()
                        }
                        .padding(6)
                    }

                    // Bottom row: app icon badge (when thumbnail shows) + optional real RAM pill
                    if thumbnail != nil || memoryText != nil {
                        VStack {
                            Spacer()
                            HStack(spacing: 4) {
                                if thumbnail != nil, let icon {
                                    Image(nsImage: icon)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 24, height: 24)
                                        .padding(4)
                                        .background(OrbitColors.cardSurface(scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                Spacer(minLength: 4)
                                if let memoryText {
                                    Text(memoryText)
                                        .font(OrbitTypography.mono)
                                        .monospacedDigit()
                                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                }
                            }
                        }
                        .padding(6)
                    }
                }
                .frame(width: width - 20, height: previewHeight)
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
                }

                // Title & subtitle (+ optional live CPU%)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(OrbitTypography.body.weight(.semibold))
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    HStack(spacing: 6) {
                        Text(subtitle)
                            .font(OrbitTypography.caption)
                            .foregroundStyle(isSelected ? OrbitColors.primaryIndigo(scheme) : OrbitColors.secondaryInk(scheme))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        if let cpuText {
                            Text(cpuText)
                                .font(OrbitTypography.mono)
                                .monospacedDigit()
                                .foregroundStyle(isSelected ? OrbitColors.primaryIndigo(scheme) : OrbitColors.secondaryInk(scheme))
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.horizontal, 4)
            }
            .padding(10)
            .frame(width: width)
            .background(
                isSelected ? OrbitColors.primaryTint(scheme) : OrbitColors.subtleWell(scheme),
                in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.control, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: OrbitTheme.Radius.control, style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? OrbitColors.primaryIndigo(scheme)
                            : (isHovering ? OrbitColors.periwinkle(scheme) : OrbitColors.hairline(scheme)),
                        lineWidth: isSelected ? 2 : 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: OrbitTheme.Radius.control, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
            if hovering {
                onHoverSelect()
            }
        }
        .accessibilityLabel("\(title), \(subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Bento switcher row for List layout with live window thumbnail & shortcut pill.
private struct BentoSwitcherListRow: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isHovering = false
    let icon: NSImage?
    let title: String
    let subtitle: String
    let thumbnail: NSImage?
    let shortcut: String?
    let memoryText: String?
    let cpuText: String?
    let isSelected: Bool
    let onHoverSelect: () -> Void
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Group {
                    if let icon {
                        Image(nsImage: icon).resizable().scaledToFit()
                    } else {
                        Image(systemName: "macwindow")
                            .font(.system(size: OrbitIconScale.large, weight: .light))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    }
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(OrbitTypography.body.weight(.semibold))
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .lineLimit(1)
                    Text(subtitle)
                        .font(OrbitTypography.caption)
                        .foregroundStyle(isSelected ? OrbitColors.primaryIndigo(scheme) : OrbitColors.secondaryInk(scheme))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 72, height: 44)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(OrbitColors.hairline(scheme), lineWidth: 1)
                        }
                }

                if let memoryText {
                    Text(memoryText)
                        .font(OrbitTypography.mono)
                        .monospacedDigit()
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                }

                if let cpuText {
                    Text(cpuText)
                        .font(OrbitTypography.mono)
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? OrbitColors.primaryIndigo(scheme) : OrbitColors.secondaryInk(scheme))
                }

                if let shortcut {
                    Text(shortcut)
                        .font(OrbitTypography.mono.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? OrbitColors.primaryIndigo(scheme) : OrbitColors.secondaryInk(scheme))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            isSelected ? OrbitColors.cardSurface(scheme) : OrbitColors.surfaceMuted(scheme).opacity(0.65),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 60)
            .background(
                isSelected ? OrbitColors.primaryTint(scheme) : OrbitColors.subtleWell(scheme),
                in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.control, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: OrbitTheme.Radius.control, style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? OrbitColors.primaryIndigo(scheme)
                            : (isHovering ? OrbitColors.periwinkle(scheme) : OrbitColors.hairline(scheme)),
                        lineWidth: isSelected ? 2 : 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: OrbitTheme.Radius.control, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
            if hovering {
                onHoverSelect()
            }
        }
        .accessibilityLabel("\(title), \(subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
