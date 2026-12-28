import SwiftUI
import AppKit
import OrbitCore

/// Native Stitch-designed Menu Bar Popover covering all 6 screens:
/// `OrbitMenuCPU`, `OrbitMenuRAM`, `OrbitMenuBattery`, `OrbitMenuNetwork`, `OrbitMenuDisk`, `OrbitMenuGPU`.
/// - Strictly toggle-gated: only tabs whose menu bar widget is enabled in Settings appear in the tab bar.
/// - Zero dummy values: unavailable hardware stats render honestly (`—` / `N/A` / `On hold`).
/// - Full-height non-collapsing Top 10 processes list with Stats.app-style inline `Quit` / `Force` controls.
struct MenuBarPopoverView: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage(OrbitPreferenceKey.appearance) private var appearance = OrbitAppearanceMode.system.rawValue
    @AppStorage(OrbitPreferenceKey.motionPreference) private var motionPreference = OrbitMotionPreference.system.rawValue
    @Namespace private var tabNamespace

    @State private var confirmingPID: Int32?
    @State private var showClipboardDrawer = false
    @State private var clipboardQuery = ""
    @State private var copiedItemID: UUID?
    @FocusState private var clipboardSearchFocused: Bool

    var onOpenWindow: (NavigationSection?) -> Void

    private var appearanceMode: OrbitAppearanceMode {
        OrbitAppearanceMode.from(storedValue: appearance)
    }

    private var reduceMotion: Bool {
        systemReduceMotion || OrbitMotionPreference.from(storedValue: motionPreference) == .reduced
    }

    private var tabAnimation: Animation? {
        reduceMotion ? nil : OrbitTheme.Motion.quick
    }

    /// Strictly shows ONLY tabs corresponding to widgets currently toggled ON in Settings → Menu Bar.
    private var visibleTabs: [MenuBarPopoverTab] {
        let enabled = model.menuBarConfig.enabledWidgets
        guard model.menuBarConfig.showInlineStats else {
            return [.cpu, .ram, .battery]
        }
        var tabs: [MenuBarPopoverTab] = []
        for widget in model.menuBarConfig.orderedWidgets where enabled.contains(widget) {
            let tab: MenuBarPopoverTab = switch widget {
            case .cpu: .cpu
            case .memory: .ram
            case .battery: .battery
            case .networkDown, .networkUp: .network
            case .storage: .disk
            case .gpu: .gpu
            }
            if !tabs.contains(tab) {
                tabs.append(tab)
            }
        }
        return tabs.isEmpty ? [.cpu, .ram, .battery] : tabs
    }

    private var activeTab: MenuBarPopoverTab {
        if visibleTabs.contains(model.selectedMenuBarTab) {
            return model.selectedMenuBarTab
        }
        return visibleTabs.first ?? .cpu
    }

    private var sortedProcesses: [ProcessRecord] {
        switch activeTab {
        case .battery:
            return Array(model.processes.sorted { $0.energyImpact > $1.energyImpact }.prefix(10))
        case .cpu, .network, .gpu:
            return Array(model.processes.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(10))
        case .ram, .disk:
            return Array(model.processes.sorted { $0.memoryBytes > $1.memoryBytes }.prefix(10))
        }
    }

    private var processHeaderLeft: String {
        switch activeTab {
        case .battery: "Top 10 by energy impact"
        case .network: "Top 10 by CPU"
        case .disk: "Top 10 by memory"
        case .gpu: "Top 10 by CPU"
        case .cpu, .ram: "Top 10 processes"
        }
    }

    private var processHeaderRight: String {
        switch activeTab {
        case .battery: "ENERGY"
        case .ram, .disk: "MEM"
        case .cpu, .network, .gpu: "CPU"
        }
    }

    private var cpuBars: [Double] {
        let pts: [Double] = model.storedHistory.count >= 2
            ? model.storedHistory.suffix(12).map(\.cpuTotal)
            : model.history.points.suffix(12).map(\.cpuTotal)
        return pad12(pts)
    }

    private var gpuBars: [Double] {
        let pts = model.storedHistory.suffix(12).compactMap(\.gpuUtilization)
        return pad12(pts)
    }

    private var networkBars: [Double] {
        let raw = model.storedHistory.suffix(12).compactMap(\.networkDownBps)
        let peak = max(1.0, raw.max() ?? 1.0)
        return pad12(raw.map { min(max($0 / peak, 0), 1) })
    }

    private func pad12(_ pts: [Double]) -> [Double] {
        if pts.count >= 12 { return Array(pts.suffix(12)) }
        return Array(repeating: 0.0, count: max(0, 12 - pts.count)) + pts
    }

    var body: some View {
        VStack(spacing: 12) {
            // Header
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    OrbitMark(size: 24, style: .appBadge)
                    Text("Orbit")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .tracking(-0.2)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                }
                Spacer()

                // Zero-space Clipboard History trigger (immediately left of Settings)
                MenuBarHeaderIconButton(
                    symbol: showClipboardDrawer ? "doc.on.clipboard.fill" : "doc.on.clipboard",
                    active: showClipboardDrawer,
                    helpText: "Clipboard History (⌥⇧V)",
                    accessibilityLabel: "Toggle Clipboard History",
                    action: toggleClipboardDrawer
                )
                .keyboardShortcut("v", modifiers: [.option, .shift])

                MenuBarHeaderIconButton(
                    symbol: "gearshape",
                    active: false,
                    helpText: "Open Settings",
                    accessibilityLabel: "Open Settings",
                    action: { onOpenWindow(.settings) }
                )
            }

            if showClipboardDrawer {
                clipboardDrawerBody
            } else {
                metricsPopoverBody
            }

            // Footer
            HStack(spacing: 8) {
                Button {
                    if showClipboardDrawer {
                        onOpenWindow(.clipboard)
                    } else {
                        let target: NavigationSection = switch activeTab {
                        case .cpu, .ram, .gpu: .systemMonitor
                        case .battery: .battery
                        case .network: .network
                        case .disk: .storage
                        }
                        onOpenWindow(target)
                    }
                } label: {
                    Text("Open Orbit")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(OrbitPrimaryButtonStyle())

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(OrbitSecondaryButtonStyle())
            }
            .padding(.top, 4)
        }
        .padding(16)
        .frame(width: 340)
        .fixedSize(horizontal: true, vertical: true)
        .background(OrbitColors.cardSurface(scheme), in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: OrbitTheme.Radius.large, style: .continuous)
                .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
        }
        .preferredColorScheme(appearanceMode.preferredColorScheme)
        .onChange(of: model.isMenuBarPopoverVisible) { _, visible in
            if !visible {
                showClipboardDrawer = false
                clipboardQuery = ""
                confirmingPID = nil
            }
        }
    }

    private func toggleClipboardDrawer() {
        confirmingPID = nil
        if reduceMotion {
            showClipboardDrawer.toggle()
        } else {
            withAnimation(tabAnimation) {
                showClipboardDrawer.toggle()
            }
        }
        if showClipboardDrawer {
            Task { @MainActor in
                await Task.yield()
                clipboardSearchFocused = true
            }
        }
    }

    @ViewBuilder
    private var metricsPopoverBody: some View {
            // Segmented Tabs — strictly shows only enabled widgets
            if visibleTabs.count > 1 {
                HStack(spacing: 4) {
                    ForEach(visibleTabs) { tab in
                        let isSelected = activeTab == tab
                        MenuBarTabButton(
                            label: shortTabLabel(tab),
                            compact: visibleTabs.count > 4,
                            isSelected: isSelected,
                            namespace: tabNamespace
                        ) {
                            confirmingPID = nil
                            if reduceMotion {
                                model.selectedMenuBarTab = tab
                            } else {
                                withAnimation(tabAnimation) {
                                    model.selectedMenuBarTab = tab
                                }
                            }
                        }
                    }
                }
                .padding(4)
                .background(OrbitColors.subtleWell(scheme), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
                }
            }

            // Active Hero Metric Card
            Group {
                switch activeTab {
                case .cpu: cpuHeroCard
                case .ram: ramHeroCard
                case .battery: batteryHeroCard
                case .network: networkHeroCard
                case .disk: diskHeroCard
                case .gpu: gpuHeroCard
                }
            }
            .id(activeTab)
            .transition(reduceMotion ? .identity : .opacity)

            // Top 10 Processes / Energy Section — direct VStack so NSPopover never collapses it
            VStack(spacing: 5) {
                HStack {
                    Text(processHeaderLeft)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    Spacer()
                    Text(processHeaderRight)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                }
                .padding(.horizontal, 4)

                if sortedProcesses.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Sampling live processes…")
                            .font(.system(size: 11.5))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    }
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    VStack(spacing: 4) {
                        ForEach(sortedProcesses) { proc in
                            MenuBarProcessRow(
                                process: proc,
                                metricText: {
                                    switch activeTab {
                                    case .battery:
                                        return String(format: "%.1f", proc.energyImpact)
                                    case .ram, .disk:
                                        return OrbitFormat.memoryBytes(proc.memoryBytes)
                                    case .cpu, .network, .gpu:
                                        return String(format: "%.1f%%", proc.cpuPercent)
                                    }
                                }(),
                                isConfirming: confirmingPID == proc.id,
                                onRequestConfirm: {
                                    confirmingPID = (confirmingPID == proc.id) ? nil : proc.id
                                },
                                onCancel: {
                                    confirmingPID = nil
                                },
                                onQuit: { force in
                                    confirmingPID = nil
                                    model.terminateProcess(proc, force: force)
                                }
                            )
                        }
                    }
                }
            }
    }

    // MARK: - Inline Clipboard Drawer (`⌥⇧V`)

    private var filteredClipboardItems: [ClipboardItem] {
        let q = clipboardQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = model.clipboard.items
        let filtered: [ClipboardItem]
        if q.isEmpty {
            filtered = source
        } else {
            filtered = source.filter { item in
                item.previewText.localizedCaseInsensitiveContains(q)
                    || (item.sourceAppName?.localizedCaseInsensitiveContains(q) ?? false)
            }
        }
        return Array(filtered.prefix(8))
    }

    private var clipboardDrawerBody: some View {
        VStack(spacing: 8) {
            HStack {
                Button {
                    toggleClipboardDrawer()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Back")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(OrbitColors.subtleWell(scheme), in: Capsule())
                }
                .buttonStyle(.plain)

                Spacer()

                Text("Clipboard")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))

                Spacer()

                Button("Clear") {
                    model.clipboard.clearHistory(keepPinned: true)
                    copiedItemID = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(model.clipboard.items.isEmpty ? OrbitColors.tertiaryInk(scheme) : OrbitColors.danger(scheme))
                .disabled(model.clipboard.items.isEmpty)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(OrbitColors.subtleWell(scheme), in: Capsule())
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                TextField("Filter clipboard (⌥⇧V)", text: $clipboardQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .focused($clipboardSearchFocused)
                if !clipboardQuery.isEmpty {
                    Button {
                        clipboardQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear clipboard filter")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(OrbitColors.subtleWell(scheme), in: Capsule())
            .overlay {
                Capsule().strokeBorder(
                    clipboardSearchFocused ? OrbitColors.primaryIndigo(scheme) : OrbitColors.hairline(scheme),
                    lineWidth: 1
                )
            }

            if filteredClipboardItems.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 20))
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                    Text(clipboardQuery.isEmpty ? "Clipboard history is empty" : "No matches for “\(clipboardQuery)”")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    Text("Copy text, links, or images locally to see them here.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        .multilineTextAlignment(.center)
                }
                .padding(.vertical, 26)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                VStack(spacing: 5) {
                    ForEach(filteredClipboardItems) { item in
                        let isCopied = copiedItemID == item.id
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.previewText)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                                    .lineLimit(2)
                                    .truncationMode(.tail)
                                HStack(spacing: 5) {
                                    Text(item.sourceAppName ?? item.kind.rawValue)
                                        .lineLimit(1)
                                    Text("·")
                                    Text(relativeTimestamp(item.createdAt))
                                        .monospacedDigit()
                                }
                                .font(.system(size: 10.5))
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Button {
                                model.clipboard.copyToPasteboard(item)
                                copiedItemID = item.id
                                Task { @MainActor in
                                    try? await Task.sleep(for: .milliseconds(1400))
                                    if copiedItemID == item.id {
                                        copiedItemID = nil
                                    }
                                }
                            } label: {
                                Text(isCopied ? "Copied" : "Copy")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(isCopied ? OrbitColors.onLimeInk : OrbitColors.primaryInk(scheme))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(
                                        isCopied ? OrbitColors.lime(scheme) : OrbitColors.cardSurface(scheme),
                                        in: Capsule()
                                    )
                                    .overlay {
                                        Capsule().stroke(isCopied ? Color.clear : OrbitColors.hairline(scheme), lineWidth: 1)
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7.5)
                        .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
        }
    }

    private func relativeTimestamp(_ date: Date) -> String {
        let elapsed = max(0, Int(Date.now.timeIntervalSince(date)))
        if elapsed < 10 { return "Just now" }
        if elapsed < 60 { return "\(elapsed)s ago" }
        let mins = elapsed / 60
        if mins < 60 { return "\(mins)m ago" }
        let hours = mins / 60
        if hours < 24 { return "\(hours)h ago" }
        return "\(hours / 24)d ago"
    }

    private func shortTabLabel(_ tab: MenuBarPopoverTab) -> String {
        if visibleTabs.count >= 5 {
            switch tab {
            case .cpu: return "CPU"
            case .ram: return "RAM"
            case .battery: return "Bat"
            case .network: return "Net"
            case .disk: return "Disk"
            case .gpu: return "GPU"
            }
        }
        return tab.rawValue
    }

    // MARK: - CPU Hero Card (`OrbitMenuCPU.html`)

    private var cpuHeroCard: some View {
        let cpu = model.snapshot.cpu
        let warm = model.snapshot.isWarm
        return VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(warm ? OrbitFormat.percent(cpu.total) : "…")
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .monospacedDigit()
                Spacer()
                Text("\(model.hostInfo.physicalCoreCount)-core · \(model.hostInfo.chipName)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .lineLimit(1)
            }

            miniBarHistory(values: cpuBars, activeColor: OrbitColors.periwinkle(scheme))

            HStack {
                Text("System \(warm ? OrbitFormat.percent(cpu.system) : "—")")
                Spacer()
                Text("User \(warm ? OrbitFormat.percent(cpu.user) : "—")")
                Spacer()
                Text("Idle \(warm ? OrbitFormat.percent(cpu.idle) : "—")")
            }
            .font(.system(size: 11.5).monospacedDigit())
            .foregroundStyle(OrbitColors.secondaryInk(scheme))
        }
        .padding(13)
        .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - RAM Hero Card (`OrbitMenuRAM.html`)

    private var ramHeroCard: some View {
        let mem = model.snapshot.memory
        let total = Double(max(mem.physicalBytes, 1))
        let appFrac = min(max(Double(mem.appMemoryBytes) / total, 0.04), 1.0)
        let wiredFrac = min(max(Double(mem.wiredBytes) / total, 0.04), max(0.04, 1.0 - appFrac))
        let compFrac = min(max(Double(mem.compressedBytes) / total, 0.03), max(0.03, 1.0 - appFrac - wiredFrac))
        let freeFrac = max(0.03, 1.0 - appFrac - wiredFrac - compFrac)

        let badgeColor: Color = switch mem.pressure {
        case .normal: OrbitColors.lime(scheme)
        case .warning: OrbitColors.warning(scheme)
        case .critical: OrbitColors.danger(scheme)
        case .unknown: OrbitColors.surfaceMuted(scheme)
        }
        let badgeInk: Color = mem.pressure == .critical ? .white : OrbitColors.onLimeInk

        return VStack(spacing: 10) {
            HStack(alignment: .center) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(OrbitFormat.percent(mem.utilization))
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .monospacedDigit()
                    Text(OrbitFormat.memoryBytes(mem.usedBytes))
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .monospacedDigit()
                }
                Spacer()
                Text(mem.pressure.rawValue)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(badgeInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(badgeColor, in: Capsule())
            }

            GeometryReader { proxy in
                let w = max(1, proxy.size.width - 12)
                HStack(spacing: 4) {
                    Capsule().fill(OrbitColors.periwinkle(scheme)).frame(width: w * appFrac)
                    Capsule().fill(OrbitColors.warning(scheme)).frame(width: w * wiredFrac)
                    Capsule().fill(OrbitColors.signal(scheme)).frame(width: w * compFrac)
                    Capsule().fill(OrbitColors.surfaceMuted(scheme)).frame(width: w * freeFrac)
                }
            }
            .frame(height: 10)

            HStack {
                Text("App \(OrbitFormat.memoryBytes(mem.appMemoryBytes))")
                Spacer()
                Text("Wired \(OrbitFormat.memoryBytes(mem.wiredBytes))")
                Spacer()
                Text("Swap \(OrbitFormat.memoryBytes(mem.swapUsedBytes))")
            }
            .font(.system(size: 11.5).monospacedDigit())
            .foregroundStyle(OrbitColors.secondaryInk(scheme))
        }
        .padding(13)
        .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Battery Hero Card (`OrbitMenuBattery.html`)

    private var batteryHeroCard: some View {
        let bat = model.snapshot.battery
        let frac = min(max(bat.chargeFraction ?? 1.0, 0), 1)
        let stateLabel = bat.hasInternalBattery ? bat.chargingState.rawValue : "AC Power"
        let pillBg: Color = bat.isLowPowerModeEnabled ? OrbitColors.warning(scheme) : OrbitColors.lime(scheme)

        return VStack(spacing: 10) {
            HStack(alignment: .center) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(bat.chargeFraction.map { OrbitFormat.percent($0) } ?? "AC")
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .monospacedDigit()
                    Text(bat.powerSource.rawValue)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                }
                Spacer()
                Text(bat.isLowPowerModeEnabled ? "Low Power" : stateLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(OrbitColors.onLimeInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(pillBg, in: Capsule())
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(OrbitColors.surfaceMuted(scheme))
                    Capsule()
                        .fill(frac <= 0.20 ? OrbitColors.danger(scheme) : OrbitColors.accent(scheme))
                        .frame(width: max(8, proxy.size.width * frac))
                }
            }
            .frame(height: 10)

            HStack(spacing: 12) {
                vitalColumn("Health", bat.maxCapacityPercent.map { "\($0)%" } ?? "—")
                Spacer()
                vitalColumn("Cycles", bat.cycleCount.map { "\($0)" } ?? "—")
                Spacer()
                vitalColumn(batteryThirdLabel(bat), batteryThirdValue(bat))
            }
        }
        .padding(13)
        .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Network Hero Card (`OrbitMenuNetwork.html`)

    private var networkHeroCard: some View {
        let net = model.snapshot.network
        let primaryIP = net.interfaces.first(where: { $0.isPrimary })?.ipv4Address ?? "—"
        let isOnline = net.connectionState == .connected

        return VStack(spacing: 10) {
            HStack(alignment: .center) {
                Text(net.connectionState.rawValue)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(OrbitColors.onLimeInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(isOnline ? OrbitColors.lime(scheme) : OrbitColors.warning(scheme), in: Capsule())
                Spacer()
                Text("\(net.primaryKind.rawValue)\(net.primaryInterface.map { " (\($0))" } ?? "")")
                    .font(.system(size: 11.5))
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .lineLimit(1)
            }

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Download")
                        .font(.system(size: 11))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    Text(net.isWarm ? OrbitFormat.byteRate(net.downloadBytesPerSecond) : "…")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Upload")
                        .font(.system(size: 11))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    Text(net.isWarm ? OrbitFormat.byteRate(net.uploadBytesPerSecond) : "…")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            miniBarHistory(values: networkBars, activeColor: OrbitColors.signal(scheme), alternateColor: OrbitColors.periwinkle(scheme))

            HStack {
                Text(primaryIP)
                Spacer()
                Text("↓ \(OrbitFormat.diskBytes(net.sessionDownloadedBytes)) · ↑ \(OrbitFormat.diskBytes(net.sessionUploadedBytes))")
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(OrbitColors.secondaryInk(scheme))
            .monospacedDigit()
        }
        .padding(13)
        .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Disk Hero Card (`OrbitMenuDisk.html`)

    private var diskHeroCard: some View {
        let vol = model.snapshot.diskVolume
        let util = min(max(vol.utilization, 0), 1)
        let freePct = vol.totalBytes > 0 ? OrbitFormat.percent(1.0 - util) : "—"
        let badgeBg: Color = util >= 0.90 ? OrbitColors.danger(scheme) : (util >= 0.78 ? OrbitColors.warning(scheme) : OrbitColors.lime(scheme))
        let badgeInk: Color = util >= 0.90 ? .white : OrbitColors.onLimeInk

        return VStack(spacing: 10) {
            HStack(alignment: .center) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(vol.totalBytes > 0 ? OrbitFormat.percent(util) : "—")
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .monospacedDigit()
                    Text("\(OrbitFormat.diskBytes(vol.usedBytes)) / \(OrbitFormat.diskBytes(vol.totalBytes))")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer()
                Text("\(freePct) free")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(badgeInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(badgeBg, in: Capsule())
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(OrbitColors.surfaceMuted(scheme))
                    Capsule()
                        .fill(util >= 0.90 ? OrbitColors.danger(scheme) : OrbitColors.signal(scheme))
                        .frame(width: max(8, proxy.size.width * util))
                }
            }
            .frame(height: 10)

            HStack {
                Text(vol.volumeName)
                    .lineLimit(1)
                Spacer()
                Text("Free \(OrbitFormat.diskBytes(vol.availableBytes))")
                    .monospacedDigit()
            }
            .font(.system(size: 11.5))
            .foregroundStyle(OrbitColors.secondaryInk(scheme))
        }
        .padding(13)
        .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - GPU Hero Card (`OrbitMenuGPU.html`)

    private var gpuHeroCard: some View {
        let gpu = model.snapshot.gpu
        let memText = gpu.inUseSystemMemoryBytes.map { OrbitFormat.memoryBytes($0) } ?? "—"

        return VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(gpu.utilization.map { OrbitFormat.percent($0) } ?? "N/A")
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .monospacedDigit()
                Spacer()
                Text(gpu.name ?? "Public API unavailable")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            miniBarHistory(values: gpuBars, activeColor: OrbitColors.signal(scheme), alternateColor: OrbitColors.periwinkle(scheme))

            HStack {
                Text("Render \(gpu.rendererUtilization.map { OrbitFormat.percent($0) } ?? "—")")
                Spacer()
                Text("Tiler \(gpu.tilerUtilization.map { OrbitFormat.percent($0) } ?? "—")")
                Spacer()
                Text("In-use \(memText)")
            }
            .font(.system(size: 11).monospacedDigit())
            .foregroundStyle(OrbitColors.secondaryInk(scheme))
        }
        .padding(13)
        .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Shared Helpers

    private func miniBarHistory(values: [Double], activeColor: Color, alternateColor: Color? = nil) -> some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(0..<12, id: \.self) { index in
                let val = index < values.count ? values[index] : 0
                let barH = max(5, CGFloat(min(max(val, 0), 1)) * 28 + 4)
                let color: Color = {
                    if val <= 0.001 || index < 2 {
                        return OrbitColors.surfaceMuted(scheme)
                    }
                    if let alternateColor, index % 3 == 2 {
                        return alternateColor
                    }
                    return activeColor
                }()
                Capsule()
                    .fill(color)
                    .frame(maxWidth: .infinity)
                    .frame(height: barH)
            }
        }
        .frame(height: 32, alignment: .bottom)
    }

    private func batteryThirdLabel(_ bat: BatteryReading) -> String {
        switch bat.chargingState {
        case .charging: "To full"
        case .discharging: "Remaining"
        case .charged, .onHold, .unknown: "Status"
        case .noBattery: "Source"
        }
    }

    private func batteryThirdValue(_ bat: BatteryReading) -> String {
        switch bat.chargingState {
        case .charging, .discharging:
            return bat.timeRemainingMinutes.flatMap { $0 > 0 ? OrbitFormat.minutesDuration($0) : nil } ?? "Calc…"
        case .charged:
            return "Full"
        case .onHold:
            return "On hold"
        case .noBattery:
            return "AC"
        case .unknown:
            return bat.powerSource.rawValue
        }
    }

    private func vitalColumn(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(OrbitColors.primaryInk(scheme))
                .monospacedDigit()
        }
    }
}

/// Process row styled faithfully after Stitch + Stats.app with hover-to-kill `✕` button
/// and inline confirmation (`Quit` | `Force` | `Cancel`) so the popover never jumps closed.
private struct MenuBarProcessRow: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isHovering = false

    let process: ProcessRecord
    let metricText: String
    let isConfirming: Bool
    let onRequestConfirm: () -> Void
    let onCancel: () -> Void
    let onQuit: (Bool) -> Void

    private var appIcon: NSImage? {
        ProcessActionService.icon(for: process.id)
    }

    var body: some View {
        HStack(spacing: 8) {
            if let appIcon {
                Image(nsImage: appIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 16, height: 16)
            } else {
                Image(systemName: "gearshape.2")
                    .font(.system(size: 11))
                    .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                    .frame(width: 16, height: 16)
            }

            Text(process.name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(OrbitColors.primaryInk(scheme))
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 4)

            if isConfirming {
                HStack(spacing: 4) {
                    Button("Quit") { onQuit(false) }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(OrbitColors.danger(scheme), in: Capsule())

                    Button("Force") { onQuit(true) }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(OrbitColors.danger(scheme))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(OrbitColors.danger(scheme).opacity(0.14), in: Capsule())

                    Button {
                        onCancel()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Text(metricText)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .monospacedDigit()

                if process.isProtected {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .frame(width: 24, height: 24)
                        .help("Protected system process")
                        .accessibilityLabel("\(process.name) is protected")
                } else {
                    OrbitCloseCircleButton(
                        action: onRequestConfirm,
                        accessibilityLabel: "Quit \(process.name)",
                        helpText: "Quit \(process.name)"
                    )
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .frame(minHeight: 32)
        .background(
            isHovering
                ? OrbitColors.surfaceMuted(scheme).opacity(0.6)
                : OrbitColors.subtleWell(scheme),
            in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.control, style: .continuous)
        )
        .onHover { isHovering = $0 }
    }
}

private struct MenuBarHeaderIconButton: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false
    let symbol: String
    let active: Bool
    let helpText: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(
                    active
                        ? OrbitColors.onInkPill(scheme)
                        : (isHovering ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme))
                )
                .frame(width: 32, height: 32)
                .background(
                    active ? OrbitColors.inkPill(scheme) : OrbitColors.subtleWell(scheme),
                    in: Circle()
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(reduceMotion ? nil : OrbitTheme.Motion.quick, value: isHovering)
        .help(helpText)
        .accessibilityLabel(accessibilityLabel)
    }
}

private struct MenuBarTabButton: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isHovering = false
    let label: String
    let compact: Bool
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: compact ? 10.5 : 11.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(
                    isSelected
                        ? OrbitColors.onInkPill(scheme)
                        : (isHovering ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme))
                )
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(OrbitColors.inkPill(scheme))
                            .matchedGeometryEffect(id: "menuBarActiveTab", in: namespace)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}
