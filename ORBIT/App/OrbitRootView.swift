import SwiftUI
import AppKit
import OrbitCore

struct OrbitRootView: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage(OrbitPreferenceKey.appearance) private var appearance = OrbitAppearanceMode.system.rawValue
    @AppStorage(OrbitPreferenceKey.motionPreference) private var motionPreference = OrbitMotionPreference.system.rawValue
    @AppStorage(OrbitPreferenceKey.animationSpeed) private var animationSpeedRaw = OrbitAnimationSpeed.regular.rawValue
    @AppStorage(OrbitPreferenceKey.featureNetworkEnabled) private var featureNetworkEnabled = true
    @AppStorage(OrbitPreferenceKey.featureBatteryEnabled) private var featureBatteryEnabled = true
    @AppStorage(OrbitPreferenceKey.featureStorageEnabled) private var featureStorageEnabled = true

    @State private var globalQuery = ""
    @State private var showSearchPopover = false
    @State private var showAlertsPopover = false
    @State private var showInfoPopover = false
    @FocusState private var searchFocused: Bool
    @Namespace private var navNamespace

    var onReplayOnboarding: () -> Void = {}

    private var appearanceMode: OrbitAppearanceMode {
        OrbitAppearanceMode.from(storedValue: appearance)
    }

    private var speedScale: Double {
        OrbitAnimationSpeed.from(storedValue: animationSpeedRaw).durationScale
    }

    private var reduceMotion: Bool {
        systemReduceMotion
            || OrbitMotionPreference.from(storedValue: motionPreference) == .reduced
            || speedScale == 0
    }

    private var microAnimation: Animation? {
        guard !reduceMotion else { return nil }
        return .timingCurve(0.22, 1, 0.36, 1, duration: max(0.08, 0.15 * speedScale))
    }

    private var activeAlertCount: Int {
        var count = 0
        if model.snapshot.memory.pressure == .warning || model.snapshot.memory.pressure == .critical { count += 1 }
        if model.snapshot.battery.isLowPowerModeEnabled { count += 1 }
        if !model.permissions.accessibility.isGranted { count += 1 }
        if !model.permissions.screenRecording.isGranted { count += 1 }
        return count
    }

    var body: some View {
        ZStack {
            OrbitColors.windowCanvas(scheme).ignoresSafeArea()

            VStack(spacing: 16) {
                // Floating Top Pill Bar (matches Stitch OrbitBentoApp.html)
                floatingTopBar
                    .padding(.horizontal, 24)
                    .padding(.top, 16)

                // Main workspace: Slim Left Vertical Icon Rail + Active Content
                HStack(alignment: .top, spacing: 16) {
                    slimIconRail
                        .padding(.top, 4)

                    detailContent
                        .id(model.selectedSection)
                        .transition(reduceMotion ? .identity : .opacity)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                .animation(microAnimation, value: model.selectedSection)
            }
        }
        .tint(OrbitColors.primaryIndigo(scheme))
        .preferredColorScheme(appearanceMode.preferredColorScheme)
        .animation(OrbitMotion.resolve(systemReduceMotion: reduceMotion, kind: .transition), value: appearanceMode)
        .orbitMotionScope()
        .onChange(of: globalQuery) { _, value in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            showSearchPopover = !trimmed.isEmpty
        }
    }

    // MARK: - Floating Top Pill Bar

    private var floatingTopBar: some View {
        HStack(spacing: 12) {
            // Left: Brand Pill + Primary 3-Tab Pill Group
            HStack(spacing: 10) {
                Button {
                    model.selectedSection = .overview
                } label: {
                    HStack(spacing: 8) {
                        OrbitMark(size: 28, style: .appBadge)
                        Text("Orbit")
                            .font(OrbitTypography.section.weight(.bold))
                            .tracking(-0.2)
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                    }
                    .padding(.leading, 5)
                    .padding(.trailing, 14)
                    .padding(.vertical, 5)
                    .background(OrbitColors.cardSurface(scheme), in: Capsule())
                    .overlay { Capsule().stroke(OrbitColors.hairline(scheme), lineWidth: 1) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Go to Orbit Overview")

                // Primary 3-section switcher (`Monitor`, `System`, `Switcher`)
                HStack(spacing: 4) {
                    topTabPill("Monitor", icon: "chart.xyaxis.line", section: .systemMonitor)
                    topTabPill("System", icon: "laptopcomputer", section: .overview)
                    topTabPill("Switcher", icon: "rectangle.on.rectangle", section: .altTab)
                }
                .padding(4)
                .background(OrbitColors.cardSurface(scheme), in: Capsule())
                .overlay { Capsule().strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1) }
            }

            Spacer(minLength: 8)

            // Center: Real working live Search Pill
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: OrbitIconScale.regular, weight: .medium))
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                TextField("Search apps, PIDs, or windows", text: $globalQuery)
                    .textFieldStyle(.plain)
                    .font(OrbitTypography.body)
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .focused($searchFocused)
                    .onSubmit {
                        performTopSearchAction()
                    }
                    .onKeyPress(.escape) {
                        globalQuery = ""
                        showSearchPopover = false
                        searchFocused = false
                        return .handled
                    }
                if !globalQuery.isEmpty {
                    Button {
                        globalQuery = ""
                        showSearchPopover = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: OrbitIconScale.regular))
                            .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minWidth: 180, idealWidth: 256, maxWidth: 296)
            .background(OrbitColors.cardSurface(scheme), in: Capsule())
            .overlay {
                Capsule().strokeBorder(
                    searchFocused ? OrbitColors.primaryIndigo(scheme) : OrbitColors.hairline(scheme),
                    lineWidth: 1
                )
            }
            .popover(isPresented: $showSearchPopover, arrowEdge: .bottom) {
                GlobalSearchPopoverView(
                    query: globalQuery,
                    applications: model.applications,
                    windows: model.discoveredWindows,
                    processes: model.processes,
                    onSelectApp: { app in
                        model.activate(app)
                        dismissSearch()
                    },
                    onSelectWindow: { win in
                        model.activateWindow(win.descriptor)
                        dismissSearch()
                    },
                    onOpenMonitor: {
                        model.selectedSection = .systemMonitor
                        dismissSearch()
                    }
                )
            }

            Spacer(minLength: 8)

            // Right: Appearance toggle + Real Alerts popover
            HStack(spacing: 8) {
                Button {
                    cycleAppearance()
                } label: {
                    Image(systemName: appearanceIcon)
                        .font(.system(size: OrbitIconScale.regular, weight: .medium))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .frame(width: 32, height: 32)
                        .background(OrbitColors.cardSurface(scheme), in: Circle())
                        .overlay { Circle().strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1) }
                }
                .buttonStyle(BentoPressStyle(reduceMotion: reduceMotion))
                .help("Appearance: \(appearanceMode.rawValue) (click to cycle)")
                .accessibilityLabel("Cycle appearance mode")

                Button {
                    model.refreshPermissions()
                    showAlertsPopover.toggle()
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "bell")
                            .font(.system(size: OrbitIconScale.regular, weight: .medium))
                            .foregroundStyle(showAlertsPopover ? OrbitColors.onInkPill(scheme) : OrbitColors.secondaryInk(scheme))
                            .frame(width: 32, height: 32)
                            .background(showAlertsPopover ? OrbitColors.inkPill(scheme) : OrbitColors.cardSurface(scheme), in: Circle())
                            .overlay { Circle().strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1) }
                        if activeAlertCount > 0 && !showAlertsPopover {
                            Circle()
                                .fill(OrbitColors.warning(scheme))
                                .frame(width: 8, height: 8)
                                .offset(x: -4, y: 4)
                        }
                    }
                }
                .buttonStyle(BentoPressStyle(reduceMotion: reduceMotion))
                .help("System status & notifications")
                .accessibilityLabel("System alerts")
                .popover(isPresented: $showAlertsPopover, arrowEdge: .bottom) {
                    SystemAlertsPopover(
                        model: model,
                        onOpenSettings: {
                            showAlertsPopover = false
                            model.selectedSection = .settings
                        },
                        onCheckUpdates: {
                            showAlertsPopover = false
                            model.checkForUpdates()
                        }
                    )
                }
            }
        }
    }

    private func topTabPill(_ label: String, icon: String, section: NavigationSection) -> some View {
        let active = model.selectedSection == section
        return TopNavPillButton(label: label, icon: icon, active: active, namespace: navNamespace) {
            if reduceMotion {
                model.selectedSection = section
            } else {
                withAnimation(microAnimation) {
                    model.selectedSection = section
                }
            }
        }
    }

    // MARK: - Slim Left Vertical Icon Rail

    private var slimIconRail: some View {
        VStack {
            VStack(spacing: 6) {
                railIconButton(section: .overview, icon: "square.grid.2x2", help: "Overview")
                railIconButton(section: .systemMonitor, icon: "cpu", help: "System Monitor")
                railIconButton(section: .altTab, icon: "arrow.left.arrow.right", help: "⌥ Tab")
                railIconButton(section: .clipboard, icon: "doc.on.clipboard", help: "Clipboard History")
                if featureStorageEnabled {
                    railIconButton(section: .storage, icon: "internaldrive", help: "Disk Analyzer")
                }
                if featureNetworkEnabled {
                    railIconButton(section: .network, icon: "antenna.radiowaves.left.and.right", help: "Network")
                }
                if featureBatteryEnabled {
                    railIconButton(section: .battery, icon: "battery.75percent", help: "Battery & Power")
                }
                railIconButton(section: .settings, icon: "gearshape", help: "Settings")
            }
            .padding(5)
            .background(OrbitColors.cardSurface(scheme), in: Capsule())
            .overlay { Capsule().stroke(OrbitColors.hairline(scheme), lineWidth: 1) }

            Spacer(minLength: 16)

            Button {
                showInfoPopover.toggle()
            } label: {
                Image(systemName: "info")
                    .font(.system(size: OrbitIconScale.regular, weight: .semibold))
                    .foregroundStyle(showInfoPopover ? OrbitColors.onInkPill(scheme) : OrbitColors.secondaryInk(scheme))
                    .frame(width: 32, height: 32)
                    .background(showInfoPopover ? OrbitColors.inkPill(scheme) : OrbitColors.cardSurface(scheme), in: Circle())
                    .overlay { Circle().strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1) }
            }
            .buttonStyle(BentoPressStyle(reduceMotion: reduceMotion))
            .help("System info & Orbit version")
            .accessibilityLabel("System information")
            .popover(isPresented: $showInfoPopover, arrowEdge: .trailing) {
                SystemInfoPopover(
                    hostInfo: model.hostInfo,
                    tier: model.entitlements.tier,
                    onCheckUpdates: {
                        showInfoPopover = false
                        model.checkForUpdates()
                    },
                    onReleaseNotes: {
                        showInfoPopover = false
                        model.showReleaseNotes()
                    }
                )
            }
        }
        .frame(width: 50)
    }

    private func railIconButton(section: NavigationSection, icon: String, help: String) -> some View {
        let active = model.selectedSection == section
        return RailIconButtonView(icon: icon, help: help, active: active, namespace: navNamespace) {
            model.selectedSection = section
        }
    }

    // MARK: - Detail Router

    @ViewBuilder
    private var detailContent: some View {
        switch model.selectedSection {
        case .overview: OverviewView()
        case .systemMonitor: SystemMonitorView()
        case .altTab: AltTabView()
        case .clipboard: ClipboardView(clipboard: model.clipboard)
        case .storage: DiskAnalyzerView()
        case .battery: BatteryView(keepAwake: model.keepAwake)
        case .network: NetworkView()
        case .settings: SettingsView(onReplayOnboarding: onReplayOnboarding)
        }
    }

    // MARK: - Helpers

    private var appearanceIcon: String {
        switch appearanceMode {
        case .light: "sun.max"
        case .dark: "moon.fill"
        case .system: "circle.lefthalf.filled"
        }
    }

    private func cycleAppearance() {
        let apply = {
            switch appearanceMode {
            case .system: appearance = OrbitAppearanceMode.light.rawValue
            case .light: appearance = OrbitAppearanceMode.dark.rawValue
            case .dark: appearance = OrbitAppearanceMode.system.rawValue
            }
        }
        if reduceMotion { apply() }
        else { withAnimation(OrbitMotion.resolve(systemReduceMotion: reduceMotion, kind: .transition), apply) }
    }

    private func dismissSearch() {
        globalQuery = ""
        showSearchPopover = false
        searchFocused = false
    }

    private func performTopSearchAction() {
        let q = globalQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        if let app = model.applications.first(where: { $0.name.localizedCaseInsensitiveContains(q) }) {
            model.activate(app)
            dismissSearch()
        } else if let win = model.discoveredWindows.first(where: { $0.descriptor.displayTitle.localizedCaseInsensitiveContains(q) }) {
            model.activateWindow(win.descriptor)
            dismissSearch()
        } else {
            model.selectedSection = .systemMonitor
            dismissSearch()
        }
    }
}

// MARK: - Real Popovers

private struct GlobalSearchPopoverView: View {
    @Environment(\.colorScheme) private var scheme
    let query: String
    let applications: [SwitchableApplication]
    let windows: [DiscoveredWindow]
    let processes: [ProcessRecord]
    let onSelectApp: (SwitchableApplication) -> Void
    let onSelectWindow: (DiscoveredWindow) -> Void
    let onOpenMonitor: () -> Void

    private var matchedApps: [SwitchableApplication] {
        Array(applications.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || ($0.bundleIdentifier?.localizedCaseInsensitiveContains(query) ?? false)
        }.prefix(4))
    }

    private var matchedWindows: [DiscoveredWindow] {
        Array(windows.filter {
            $0.descriptor.displayTitle.localizedCaseInsensitiveContains(query)
                || $0.descriptor.appName.localizedCaseInsensitiveContains(query)
        }.prefix(4))
    }

    private var matchedProcesses: [ProcessRecord] {
        Array(processes.filter {
            $0.name.localizedCaseInsensitiveContains(query) || "\($0.id)".contains(query)
        }.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if matchedApps.isEmpty && matchedWindows.isEmpty && matchedProcesses.isEmpty {
                Text("No apps, windows, or processes match “\(query)”.")
                    .font(OrbitTypography.caption)
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .padding(8)
            } else {
                if !matchedApps.isEmpty {
                    sectionLabel("Applications")
                    ForEach(matchedApps) { app in
                        Button { onSelectApp(app) } label: {
                            HStack(spacing: 8) {
                                if let icon = app.icon {
                                    Image(nsImage: icon).resizable().scaledToFit().frame(width: 18, height: 18)
                                } else {
                                    Image(systemName: "app.dashed").frame(width: 18, height: 18)
                                }
                                Text(app.name).font(OrbitTypography.body.weight(.medium)).lineLimit(1)
                                Spacer()
                                Text("Switch").font(OrbitTypography.caption).foregroundStyle(OrbitColors.primaryIndigo(scheme))
                            }
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !matchedWindows.isEmpty {
                    sectionLabel("Windows")
                    ForEach(matchedWindows) { win in
                        Button { onSelectWindow(win) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "macwindow").font(.system(size: OrbitIconScale.regular)).frame(width: 18)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(win.descriptor.displayTitle).font(OrbitTypography.caption.weight(.medium)).lineLimit(1)
                                    Text(win.descriptor.appName).font(OrbitTypography.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !matchedProcesses.isEmpty {
                    sectionLabel("Processes")
                    ForEach(matchedProcesses) { proc in
                        Button(action: onOpenMonitor) {
                            HStack(spacing: 8) {
                                Image(systemName: "gearshape.2").font(.system(size: OrbitIconScale.small)).frame(width: 18)
                                Text(proc.name).font(OrbitTypography.caption.weight(.medium)).lineLimit(1)
                                Spacer()
                                Text("PID \(proc.id)")
                                    .font(OrbitTypography.mono)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 320)
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title.uppercased())
            .font(OrbitTypography.caption.weight(.semibold))
            .tracking(0.8)
            .foregroundStyle(OrbitColors.secondaryInk(scheme))
            .padding(.horizontal, 8)
            .padding(.top, 4)
    }
}

private struct TopNavPillButton: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isHovering = false
    let label: String
    let icon: String
    let active: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(OrbitTypography.body.weight(active ? .semibold : .medium))
                    .symbolVariant(active ? .fill : .none)
                Text(label)
                    .font(OrbitTypography.body.weight(active ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(
                active
                    ? OrbitColors.onInkPill(scheme)
                    : (isHovering ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme))
            )
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background {
                if active {
                    Capsule()
                        .fill(OrbitColors.inkPill(scheme))
                        .matchedGeometryEffect(id: "topPrimaryNavPill", in: namespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

private struct RailIconButtonView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isHovering = false
    let icon: String
    let help: String
    let active: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(OrbitTypography.section.weight(active ? .semibold : .medium))
                .symbolVariant(active ? .fill : .none)
                .foregroundStyle(
                    active
                        ? OrbitColors.onInkPill(scheme)
                        : (isHovering ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme))
                )
                .frame(width: 36, height: 36)
                .background {
                    if active {
                        Circle()
                            .fill(OrbitColors.inkPill(scheme))
                            .matchedGeometryEffect(id: "railActiveIcon", in: namespace)
                    } else if isHovering {
                        Circle().fill(OrbitColors.subtleWell(scheme))
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

private struct SystemAlertsPopover: View {
    @ObservedObject var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme
    let onOpenSettings: () -> Void
    let onCheckUpdates: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("System status")
                .font(OrbitTypography.body.weight(.semibold))
                .foregroundStyle(OrbitColors.primaryInk(scheme))

            Divider()

            statusRow(
                "Memory pressure",
                value: model.snapshot.memory.pressure.rawValue,
                color: model.snapshot.memory.pressure == .normal ? OrbitColors.accent(scheme) : OrbitColors.warning(scheme)
            )
            statusRow(
                "Accessibility",
                value: model.permissions.accessibility.isGranted ? "Granted" : "Not granted",
                color: model.permissions.accessibility.isGranted ? OrbitColors.accent(scheme) : OrbitColors.warning(scheme)
            )
            statusRow(
                "Screen Recording",
                value: model.permissions.screenRecording.isGranted ? "Granted" : "Not granted",
                color: model.permissions.screenRecording.isGranted ? OrbitColors.accent(scheme) : OrbitColors.warning(scheme)
            )
            if model.snapshot.battery.isLowPowerModeEnabled {
                statusRow("Low Power Mode", value: "Active", color: OrbitColors.warning(scheme))
            }

            Divider()

            HStack(spacing: 8) {
                Button("Check Updates", action: onCheckUpdates)
                    .buttonStyle(OrbitSecondaryButtonStyle())
                Spacer()
                Button("Settings", action: onOpenSettings)
                    .buttonStyle(OrbitPrimaryButtonStyle())
            }
        }
        .padding(16)
        .frame(width: 280)
    }

    private func statusRow(_ label: String, value: String, color: Color) -> some View {
        HStack {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).font(OrbitTypography.caption).foregroundStyle(OrbitColors.primaryInk(scheme))
            Spacer()
            Text(value).font(OrbitTypography.mono).monospacedDigit().foregroundStyle(OrbitColors.secondaryInk(scheme))
        }
    }
}

private struct SystemInfoPopover: View {
    @Environment(\.colorScheme) private var scheme
    let hostInfo: OrbitHostInfo
    let tier: EntitlementTier
    let onCheckUpdates: () -> Void
    let onReleaseNotes: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                OrbitMark(size: 28, style: .appBadge)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Orbit v\(hostInfo.appVersion)")
                        .font(OrbitTypography.body.weight(.bold))
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .monospacedDigit()
                    Text("Build \(hostInfo.buildNumber) · \(tier.rawValue.capitalized)")
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .monospacedDigit()
                }
            }

            Divider()

            infoRow("Chip", hostInfo.chipName)
            infoRow("Cores", hostInfo.topologySummary)
            infoRow("macOS", hostInfo.osVersion)
            infoRow("Arch", hostInfo.architecture)

            Divider()

            HStack(spacing: 8) {
                Button("Release Notes", action: onReleaseNotes)
                    .buttonStyle(OrbitSecondaryButtonStyle())
                Spacer()
                Button("Check Updates", action: onCheckUpdates)
                    .buttonStyle(OrbitPrimaryButtonStyle())
            }
        }
        .padding(16)
        .frame(width: 280)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(OrbitTypography.caption).foregroundStyle(OrbitColors.secondaryInk(scheme))
            Spacer()
            Text(value).font(OrbitTypography.mono).foregroundStyle(OrbitColors.primaryInk(scheme)).monospacedDigit()
        }
    }
}
