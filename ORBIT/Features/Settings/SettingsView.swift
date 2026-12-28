import SwiftUI
import AppKit
import OrbitCore

struct SettingsView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage(OrbitPreferenceKey.motionPreference) private var motionPreference = OrbitMotionPreference.system.rawValue
    @AppStorage(OrbitPreferenceKey.animationSpeed) private var animationSpeedRaw = OrbitAnimationSpeed.regular.rawValue
    @State private var selection: SettingsCategory = .general
    @Namespace private var tabNamespace
    var onReplayOnboarding: () -> Void = {}

    private var speedScale: Double {
        OrbitAnimationSpeed.from(storedValue: animationSpeedRaw).durationScale
    }

    private var reduceMotion: Bool {
        systemReduceMotion
            || OrbitMotionPreference.from(storedValue: motionPreference) == .reduced
            || speedScale == 0
    }

    private var tabAnimation: Animation? {
        guard !reduceMotion else { return nil }
        return .timingCurve(0.23, 1, 0.32, 1, duration: max(0.09, 0.16 * speedScale))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Text(selection.pageTitle)
                    .font(OrbitTypography.pageTitle)
                    .tracking(-0.35)
                    .foregroundStyle(OrbitColors.primaryInk(scheme))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(SettingsCategory.allCases) { category in
                            let isSelected = selection == category
                            Button {
                                withAnimation(tabAnimation) {
                                    selection = category
                                }
                            } label: {
                                Text(category.shortLabel)
                                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? OrbitColors.onInkPill(scheme) : OrbitColors.secondaryInk(scheme))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background {
                                        if isSelected {
                                            Capsule()
                                                .fill(OrbitColors.inkPill(scheme))
                                                .matchedGeometryEffect(id: "settingsCategoryPill", in: tabNamespace)
                                        }
                                    }
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(4)
                    .background(OrbitColors.subtleWell(scheme), in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
                    }
                }
            }
            .padding(.horizontal, OrbitTheme.Spacing.page)
            .padding(.top, 20)
            .padding(.bottom, 14)

            OrbitRowDivider()

            ScrollView {
                SettingsDetail(category: selection, onReplayOnboarding: onReplayOnboarding)
                    .id(selection)
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: 4)))
                    .padding(.horizontal, OrbitTheme.Spacing.page)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .animation(tabAnimation, value: selection)
        }
    }
}

private enum SettingsCategory: String, CaseIterable, Identifiable {
    case general
    case appearance
    case monitoring
    case menuBar
    case windowSwitcher
    case shortcuts
    case privacy
    case license
    case about

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .monitoring: "Monitoring"
        case .menuBar: "Menu Bar"
        case .windowSwitcher: "⌥ Tab"
        case .shortcuts: "Shortcuts"
        case .privacy: "Privacy"
        case .license: "License"
        case .about: "About"
        }
    }

    var pageTitle: String {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .monitoring: "System Monitoring"
        case .menuBar: "Menu Bar"
        case .windowSwitcher: "⌥ Tab Switcher"
        case .shortcuts: "Keyboard Shortcuts"
        case .privacy: "Privacy & Permissions"
        case .license: "Orbit Pro"
        case .about: "About & Updates"
        }
    }
}

private struct SettingsDetail: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme
    let category: SettingsCategory
    let onReplayOnboarding: () -> Void

    @AppStorage(OrbitPreferenceKey.appearance) private var appearance = OrbitAppearanceMode.system.rawValue
    @AppStorage(OrbitPreferenceKey.motionPreference) private var motionPreference = OrbitMotionPreference.system.rawValue
    @AppStorage(OrbitPreferenceKey.animationSpeed) private var animationSpeed = OrbitAnimationSpeed.regular.rawValue
    @AppStorage(OrbitPreferenceKey.monitoringInterval) private var monitoringInterval = 2.0
    @AppStorage(OrbitPreferenceKey.showInDock) private var showInDock = true
    @State private var confirmClearHistory = false
    @State private var selectedExcludedBundle: String?
    @StateObject private var launchAtLogin = LaunchAtLoginService()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch category {
            case .general: general
            case .appearance: appearanceControls
            case .monitoring: monitoringControls
            case .menuBar: menuBarControls
            case .windowSwitcher: switcherControls
            case .shortcuts: shortcutsControls
            case .privacy: privacyControls
            case .license: licenseControls
            case .about: aboutControls
            }
        }
        .frame(maxWidth: 680, alignment: .leading)
    }

    // MARK: - General

    private var general: some View {
        VStack(spacing: 16) {
            OrbitGroupedSection {
                OrbitSettingsRow(
                    title: "Show onboarding again",
                    subtitle: "Replay the standalone translucent first-run walkthrough.",
                    symbol: "sparkles",
                    symbolTint: OrbitColors.controlAccent
                ) {
                    Button("Replay") { onReplayOnboarding() }
                        .buttonStyle(OrbitSecondaryButtonStyle())
                }
                OrbitRowDivider()
                OrbitSettingsRow(
                    title: "Show icon in Dock",
                    subtitle: "Turn off to run Orbit quietly from the menu bar only.",
                    symbol: "dock.rectangle",
                    symbolTint: OrbitColors.primaryIndigo(scheme)
                ) {
                    Toggle("Show icon in Dock", isOn: $showInDock)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .tint(OrbitColors.primaryIndigo(scheme))
                        .onChange(of: showInDock) { _, visible in
                            NSApp.setActivationPolicy(visible ? .regular : .accessory)
                            if visible {
                                NSApp.activate(ignoringOtherApps: true)
                            }
                        }
                }
                OrbitRowDivider()
                OrbitSettingsRow(
                    title: "Launch at login",
                    subtitle: launchAtLogin.statusMessage ?? "Start Orbit automatically when you sign in to macOS.",
                    symbol: "power",
                    symbolTint: OrbitColors.primaryIndigo(scheme)
                ) {
                    Toggle(
                        "Launch at login",
                        isOn: Binding(
                            get: { launchAtLogin.isEnabled },
                            set: { launchAtLogin.setEnabled($0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(OrbitColors.primaryIndigo(scheme))
                }
            }

            OrbitGroupedSection("Battery Notifications") {
                OrbitSettingsRow(
                    title: "Low battery alert",
                    subtitle: "Notify once per discharge cycle when battery drops below threshold.",
                    symbol: "battery.25percent",
                    symbolTint: OrbitColors.warning(scheme)
                ) {
                    HStack(spacing: 8) {
                        if model.batteryAlerts.lowBatteryEnabled {
                            OrbitPillMenu("\(model.batteryAlerts.lowBatteryThreshold)%") {
                                ForEach([10, 15, 20, 30], id: \.self) { level in
                                    Button("\(level)%") {
                                        model.batteryAlerts.lowBatteryThreshold = level
                                    }
                                }
                            }
                        }
                        Toggle(
                            "Low battery alert",
                            isOn: Binding(
                                get: { model.batteryAlerts.lowBatteryEnabled },
                                set: { model.batteryAlerts.lowBatteryEnabled = $0 }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(
                    title: "Full charge alert",
                    subtitle: "Notify once when your Mac reaches 100%.",
                    symbol: "battery.100percent.bolt",
                    symbolTint: OrbitColors.accent(scheme)
                ) {
                    Toggle(
                        "Full charge alert",
                        isOn: Binding(
                            get: { model.batteryAlerts.fullChargeAlertEnabled },
                            set: { model.batteryAlerts.fullChargeAlertEnabled = $0 }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
            }
        }
    }

    // MARK: - Appearance (inspired by reference Appearance layout)

    private var appearanceControls: some View {
        VStack(spacing: 16) {
            OrbitGroupedSection("Color Mode") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        ForEach(OrbitAppearanceMode.allCases) { mode in
                            ThemePreviewTile(mode: mode, isSelected: appearance == mode.rawValue) {
                                appearance = mode.rawValue
                            }
                        }
                    }
                    Text("System follows macOS automatically. Light and Dark use intentionally tuned neutral surfaces rather than naive inversions.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                }
                .padding(16)
            }

            OrbitGroupedSection("Animations") {
                OrbitSettingsRow(title: "Animation speed") {
                    OrbitPillMenu(OrbitAnimationSpeed.from(storedValue: animationSpeed).rawValue) {
                        ForEach(OrbitAnimationSpeed.allCases) { speed in
                            Button(speed.rawValue) { animationSpeed = speed.rawValue }
                        }
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(
                    title: "Motion accessibility",
                    subtitle: "macOS Reduce Motion always overrides this preference."
                ) {
                    OrbitPillMenu(OrbitMotionPreference.from(storedValue: motionPreference).rawValue) {
                        ForEach(OrbitMotionPreference.allCases) { pref in
                            Button(pref.rawValue) { motionPreference = pref.rawValue }
                        }
                    }
                }
            }

            OrbitGroupedSection("⌥ Tab") {
                OrbitSettingsRow(title: "List width") {
                    OrbitPillMenu(model.switcherConfig.listWidth.rawValue) {
                        ForEach(SwitcherListWidth.allCases) { width in
                            Button(width.rawValue) {
                                var updated = model.switcherConfig
                                updated.listWidth = width
                                model.updateSwitcherConfig(updated)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Monitoring (inspired by reference System Monitoring layout)

    private var monitoringControls: some View {
        VStack(spacing: 16) {
            OrbitGroupedSection {
                OrbitSettingsRow(
                    title: "Update frequency",
                    symbol: "timer",
                    symbolTint: OrbitColors.primaryInk(scheme)
                ) {
                    OrbitPillMenu("\(Int(monitoringInterval))s") {
                        ForEach([1.0, 2.0, 5.0], id: \.self) { interval in
                            Button("\(Int(interval))s") {
                                monitoringInterval = interval
                                model.updateSamplingInterval(interval)
                            }
                        }
                    }
                }
                OrbitRowDivider()
                Text("Choosing a longer update frequency period improves energy usage on your Mac. Shared sampling updates Overview, System Monitor, live charts, SQLite history, and the menu bar from one collector.")
                    .font(.system(size: 12))
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            OrbitGroupedSection("Local SQLite History") {
                OrbitSettingsRow(title: "Retention window") {
                    OrbitPillMenu(model.historyRetention.rawValue) {
                        ForEach(HistoryRetentionPolicy.allCases) { policy in
                            Button(policy.rawValue) {
                                model.updateHistoryRetention(policy)
                            }
                        }
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(
                    title: "Stored samples",
                    subtitle: "\(OrbitFormat.count(model.storedSampleCount, singular: "sample")) saved locally (cap \(model.historyRetention.maxRows) rows)."
                ) {
                    Button("Clear History") { confirmClearHistory = true }
                        .buttonStyle(OrbitDestructiveButtonStyle())
                        .confirmationDialog(
                            "Clear local monitoring history?",
                            isPresented: $confirmClearHistory,
                            titleVisibility: .visible
                        ) {
                            Button("Clear All Samples", role: .destructive) {
                                model.clearHistory()
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("All locally stored SQLite CPU, memory, swap, network, and GPU samples will be removed permanently.")
                        }
                }
            }
        }
    }

    // MARK: - Menu Bar

    private var menuBarControls: some View {
        VStack(spacing: 16) {
            OrbitGroupedSection("Visibility & Style") {
                OrbitSettingsRow(
                    title: "Show live usage in menu bar",
                    subtitle: "Disable to keep CPU, memory, and network hidden behind the Orbit icon."
                ) {
                    Toggle(
                        "Show live usage",
                        isOn: Binding(
                            get: { model.menuBarConfig.showInlineStats },
                            set: { show in
                                var updated = model.menuBarConfig
                                updated.showInlineStats = show
                                if show && updated.format == .iconOnly { updated.format = .compact }
                                model.updateMenuBarConfig(updated)
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Format") {
                    OrbitPillMenu(model.menuBarConfig.format.rawValue) {
                        ForEach(MenuBarDisplayFormat.allCases) { fmt in
                            Button(fmt.rawValue) {
                                var updated = model.menuBarConfig
                                updated.format = fmt
                                updated.showInlineStats = fmt != .iconOnly
                                model.updateMenuBarConfig(updated)
                            }
                        }
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Show one decimal place") {
                    Toggle(
                        "Show decimals",
                        isOn: Binding(
                            get: { model.menuBarConfig.showDecimals },
                            set: { value in
                                var updated = model.menuBarConfig
                                updated.showDecimals = value
                                model.updateMenuBarConfig(updated)
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!model.menuBarConfig.showInlineStats || model.menuBarConfig.format == .iconOnly)
                }
            }

            OrbitGroupedSection("Widgets & Order") {
                ForEach(Array(model.menuBarConfig.orderedWidgets.enumerated()), id: \.element.id) { index, widget in
                    if index > 0 { OrbitRowDivider() }
                    OrbitSettingsRow(title: widget.displayName, symbol: widget.symbol, symbolTint: OrbitColors.controlAccent) {
                        HStack(spacing: 8) {
                            Button {
                                var updated = model.menuBarConfig
                                updated.moveWidget(at: index, offset: -1)
                                model.updateMenuBarConfig(updated)
                            } label: {
                                Image(systemName: "chevron.up").font(.system(size: 11, weight: .semibold))
                            }
                            .buttonStyle(.borderless)
                            .disabled(index == 0)

                            Button {
                                var updated = model.menuBarConfig
                                updated.moveWidget(at: index, offset: 1)
                                model.updateMenuBarConfig(updated)
                            } label: {
                                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                            }
                            .buttonStyle(.borderless)
                            .disabled(index == model.menuBarConfig.orderedWidgets.count - 1)

                            Toggle(
                                widget.displayName,
                                isOn: Binding(
                                    get: { model.menuBarConfig.enabledWidgets.contains(widget) },
                                    set: { enabled in
                                        var updated = model.menuBarConfig
                                        updated.setEnabled(enabled, for: widget)
                                        model.updateMenuBarConfig(updated)
                                    }
                                )
                            )
                            .labelsHidden()
                            .toggleStyle(.switch)
                        }
                    }
                }
                OrbitRowDivider()
                HStack(spacing: 10) {
                    Text("Live preview")
                        .font(.system(size: 12))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    Spacer()
                    Image(nsImage: OrbitMenuBarRenderer.renderStatusImage(entries: model.menuBarEntries))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(OrbitColors.subtleWell(scheme), in: Capsule())
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
    }

    // MARK: - Window Switcher (inspired by reference Window Manager layout)

    private var switcherControls: some View {
        VStack(spacing: 16) {
            OrbitGroupedSection {
                OrbitSettingsRow(
                    title: "Enable ⌥ Tab switcher",
                    subtitle: "Hold modifier and tap Tab repeatedly; release modifier to switch."
                ) {
                    HStack(spacing: 10) {
                        Button("Preview") {
                            model.previewSwitcherOverlay(mode: model.switcherMode)
                        }
                        .buttonStyle(OrbitSecondaryButtonStyle())

                        Toggle(
                            "Enable global hotkey",
                            isOn: Binding(
                                get: { model.switcherConfig.enableGlobalHotkey },
                                set: { value in
                                    var updated = model.switcherConfig
                                    updated.enableGlobalHotkey = value
                                    model.updateSwitcherConfig(updated)
                                }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(
                    title: "Enable window management & snapping",
                    subtitle: "Uses macOS Accessibility to snap the active window or apply saved layouts."
                ) {
                    Toggle(
                        "Enable window management",
                        isOn: Binding(
                            get: { model.windowMgmtConfig.enabled },
                            set: { enabled in
                                var updated = model.windowMgmtConfig
                                updated.enabled = enabled
                                model.updateWindowManagementConfig(updated)
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                if model.windowMgmtConfig.enabled {
                    OrbitRowDivider()
                    OrbitSettingsRow(title: "Window gap") {
                        OrbitPillMenu("\(Int(model.windowMgmtConfig.windowGapPoints)) pt") {
                            ForEach([0.0, 4.0, 8.0, 12.0, 16.0], id: \.self) { gap in
                                Button("\(Int(gap)) pt") {
                                    var updated = model.windowMgmtConfig
                                    updated.windowGapPoints = gap
                                    model.updateWindowManagementConfig(updated)
                                }
                            }
                        }
                    }
                    OrbitRowDivider()
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Quick snap active window")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 8)], spacing: 8) {
                            ForEach(WindowSnapAction.allCases) { action in
                                Button {
                                    model.snapFrontmostWindow(action)
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: action.symbol)
                                            .font(.system(size: 11))
                                        Text(action.rawValue)
                                            .font(.system(size: 11, weight: .medium))
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                    OrbitRowDivider()
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            HStack(spacing: 6) {
                                Text("Saved & preset layouts")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                if !model.isFeatureAvailable(.customLayouts) {
                                    OrbitPill(title: "Pro", tint: OrbitColors.warning(scheme))
                                }
                            }
                            Spacer()
                            Button("+ Save 2-Col Copy") {
                                var updated = model.windowMgmtConfig
                                let idx = updated.customLayouts.count + 1
                                updated.addCustomLayout(
                                    name: "Custom Layout \(idx)",
                                    zones: [
                                        LayoutZone(name: "Primary", x: 0, y: 0, width: 0.62, height: 1),
                                        LayoutZone(name: "Side", x: 0.62, y: 0, width: 0.38, height: 1)
                                    ]
                                )
                                model.updateWindowManagementConfig(updated)
                            }
                            .buttonStyle(OrbitGhostButtonStyle())
                        }
                        ForEach(model.windowMgmtConfig.allLayouts) { layout in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(layout.name)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                                    Text("\(OrbitFormat.count(layout.zones.count, singular: "zone"))\(layout.isBuiltIn ? " · Preset" : " · Custom")")
                                        .font(.system(size: 11))
                                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                }
                                Spacer()
                                if !layout.isBuiltIn {
                                    Button(role: .destructive) {
                                        var updated = model.windowMgmtConfig
                                        updated.deleteCustomLayout(id: layout.id)
                                        model.updateWindowManagementConfig(updated)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(OrbitColors.danger(scheme))
                                    }
                                    .buttonStyle(.borderless)
                                    .help("Delete custom layout")
                                }
                                Button("Apply") {
                                    model.applyWindowLayout(layout)
                                }
                                .buttonStyle(OrbitSecondaryButtonStyle())
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                    .padding(16)
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Global shortcut") {
                    OrbitPillMenu(model.switcherConfig.hotkeyPreset.displayName, disabled: !model.switcherConfig.enableGlobalHotkey) {
                        ForEach(SwitcherHotkeyPreset.allCases) { preset in
                            Button(preset.displayName) {
                                var updated = model.switcherConfig
                                updated.hotkeyPreset = preset
                                model.updateSwitcherConfig(updated)
                            }
                        }
                    }
                }
                if case .conflict(let preset, _) = model.hotkeyStatus {
                    OrbitRowDivider()
                    HStack(spacing: 8) {
                        OrbitPill(
                            title: "\(preset.displayName) is in use by another app — choose another shortcut.",
                            tint: OrbitColors.warning(scheme),
                            systemImage: "exclamationmark.triangle"
                        )
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                OrbitRowDivider()
                OrbitSettingsRow(
                    title: "Replace system ⌘ + Tab",
                    subtitle: "Optional Accessibility-gated tap. Falls back cleanly if permission is denied."
                ) {
                    Toggle(
                        "Replace system ⌘ + Tab",
                        isOn: Binding(
                            get: { model.switcherConfig.replaceCommandTab },
                            set: { value in
                                var updated = model.switcherConfig
                                updated.replaceCommandTab = value
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                if model.switcherConfig.replaceCommandTab && !model.permissions.accessibility.isGranted {
                    OrbitRowDivider()
                    HStack(spacing: 10) {
                        OrbitPill(title: "Waiting for Accessibility", tint: OrbitColors.warning(scheme), systemImage: "lock.shield")
                        Spacer()
                        Button("Open Settings…") {
                            PermissionCheckService.requestAccessibility()
                        }
                        .buttonStyle(OrbitSecondaryButtonStyle())
                        Button("Re-check") { model.refreshPermissions() }
                            .buttonStyle(OrbitGhostButtonStyle())
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
            }

            OrbitGroupedSection("Layout & Behavior") {
                OrbitSettingsRow(title: "Default mode") {
                    OrbitPillMenu(model.switcherConfig.defaultMode.rawValue) {
                        ForEach(SwitcherMode.allCases) { mode in
                            Button(mode.rawValue) {
                                var updated = model.switcherConfig
                                updated.defaultMode = mode
                                model.updateSwitcherConfig(updated)
                            }
                        }
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Layout style") {
                    OrbitPillMenu(model.switcherConfig.layout.rawValue) {
                        ForEach(SwitcherLayoutStyle.allCases) { layout in
                            Button(layout.rawValue) {
                                var updated = model.switcherConfig
                                updated.layout = layout
                                model.updateSwitcherConfig(updated)
                            }
                        }
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "List width") {
                    OrbitPillMenu(model.switcherConfig.listWidth.rawValue) {
                        ForEach(SwitcherListWidth.allCases) { width in
                            Button(width.rawValue) {
                                var updated = model.switcherConfig
                                updated.listWidth = width
                                model.updateSwitcherConfig(updated)
                            }
                        }
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Item spacing") {
                    OrbitPillMenu(model.switcherConfig.itemSpacing.rawValue) {
                        ForEach(SwitcherItemSpacing.allCases) { spacing in
                            Button(spacing.rawValue) {
                                var updated = model.switcherConfig
                                updated.itemSpacing = spacing
                                model.updateSwitcherConfig(updated)
                            }
                        }
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Sorting") {
                    OrbitPillMenu(model.switcherConfig.sortOrder.rawValue) {
                        ForEach(SwitcherSortOrder.allCases) { order in
                            Button(order.rawValue) {
                                var updated = model.switcherConfig
                                updated.sortOrder = order
                                model.updateSwitcherConfig(updated)
                            }
                        }
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Thumbnail size") {
                    OrbitPillMenu(model.switcherConfig.thumbnailSize.rawValue) {
                        ForEach(SwitcherThumbnailSize.allCases) { size in
                            Button(size.rawValue) {
                                var updated = model.switcherConfig
                                updated.thumbnailSize = size
                                model.updateSwitcherConfig(updated)
                            }
                        }
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Monitor placement") {
                    OrbitPillMenu(model.switcherConfig.monitorPlacement.rawValue) {
                        ForEach(SwitcherMonitorPlacement.allCases) { place in
                            Button(place.rawValue) {
                                var updated = model.switcherConfig
                                updated.monitorPlacement = place
                                model.updateSwitcherConfig(updated)
                            }
                        }
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Live window thumbnails", subtitle: "Uses Screen Recording permission when granted.") {
                    Toggle(
                        "Live thumbnails",
                        isOn: Binding(
                            get: { model.switcherConfig.showWindowThumbnails },
                            set: { value in
                                var updated = model.switcherConfig
                                updated.showWindowThumbnails = value
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Include windows on other Spaces") {
                    Toggle(
                        "Off-screen windows",
                        isOn: Binding(
                            get: { model.switcherConfig.includeOffScreenWindows },
                            set: { value in
                                var updated = model.switcherConfig
                                updated.includeOffScreenWindows = value
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
            }

            // Excluded apps box with + / - footer bar matching native macOS Settings
            OrbitGroupedSection {
                HStack {
                    Text("Ignored apps")
                        .font(.system(size: 13.5))
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                    Spacer()
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .help("Excluded apps are hidden from the window switcher.")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                OrbitRowDivider()

                if model.switcherConfig.excludedBundleIdentifiers.isEmpty {
                    Text("No apps excluded.")
                        .font(.system(size: 12))
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        .frame(maxWidth: .infinity, minHeight: 56)
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.switcherConfig.excludedBundleIdentifiers, id: \.self) { bid in
                            HStack {
                                Text(bid)
                                    .font(OrbitTypography.monoValue)
                                    .foregroundStyle(selectedExcludedBundle == bid ? OrbitColors.onAccentInk(scheme) : OrbitColors.primaryInk(scheme))
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(selectedExcludedBundle == bid ? OrbitColors.controlAccent : Color.clear)
                            .contentShape(Rectangle())
                            .onTapGesture { selectedExcludedBundle = bid }
                        }
                    }
                    .frame(minHeight: 56, alignment: .top)
                }

                OrbitRowDivider()

                HStack(spacing: 0) {
                    Menu {
                        let candidates = model.applications.compactMap { app -> (String, String)? in
                            guard let bid = app.bundleIdentifier,
                                  !model.switcherConfig.excludedBundleIdentifiers.contains(bid) else { return nil }
                            return (app.name, bid)
                        }
                        if candidates.isEmpty {
                            Text("All running apps already excluded")
                        } else {
                            ForEach(candidates, id: \.1) { name, bid in
                                Button(name) {
                                    var updated = model.switcherConfig
                                    updated.toggleExclusion(bundleIdentifier: bid)
                                    model.updateSwitcherConfig(updated)
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 28, height: 24)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 30, height: 26)
                    .accessibilityLabel("Exclude running app")

                    Rectangle().fill(OrbitColors.hairline(scheme)).frame(width: 1, height: 14)

                    Button {
                        if let bid = selectedExcludedBundle {
                            var updated = model.switcherConfig
                            updated.toggleExclusion(bundleIdentifier: bid)
                            model.updateSwitcherConfig(updated)
                            selectedExcludedBundle = nil
                        }
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(selectedExcludedBundle == nil ? OrbitColors.tertiaryInk(scheme) : OrbitColors.primaryInk(scheme))
                            .frame(width: 28, height: 24)
                    }
                    .buttonStyle(.plain)
                    .disabled(selectedExcludedBundle == nil)
                    .accessibilityLabel("Remove selected excluded app")

                    Spacer()
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - Keyboard Shortcuts (grouped card style matching reference screenshots)

    private var shortcutsControls: some View {
        VStack(spacing: 16) {
            OrbitGroupedSection("⌥ Tab") {
                OrbitShortcutRow(
                    title: "Open ⌥ Tab / Next Window",
                    keyLabel: model.switcherConfig.enableGlobalHotkey ? model.switcherConfig.hotkeyPreset.displayName : "None",
                    onClear: model.switcherConfig.enableGlobalHotkey ? {
                        var updated = model.switcherConfig
                        updated.enableGlobalHotkey = false
                        model.updateSwitcherConfig(updated)
                    } : nil
                )
                OrbitRowDivider()
                OrbitShortcutRow(
                    title: "Select Previous Window",
                    keyLabel: (model.switcherConfig.enableGlobalHotkey ? model.switcherConfig.hotkeyPreset.backwardDisplayName : nil) ?? "⇧ Tab"
                )
                OrbitRowDivider()
                OrbitShortcutRow(title: "Search", keyLabel: "⌥ S")
                OrbitRowDivider()
                OrbitShortcutRow(title: "Toggle Applications / Windows", keyLabel: "⌘ M")
                OrbitRowDivider()
                OrbitShortcutRow(
                    title: "Replace System ⌘ + Tab",
                    keyLabel: "⌘ ⇥",
                    badge: model.commandTabStatus == .active ? "Active" : "Optional",
                    badgeTint: model.commandTabStatus == .active ? OrbitColors.accent(scheme) : OrbitColors.secondaryInk(scheme)
                )
            }

            OrbitGroupedSection("General") {
                OrbitShortcutRow(title: "Refresh Live Metrics", keyLabel: "⌘ R")
                OrbitRowDivider()
                OrbitShortcutRow(title: "Open Orbit", keyLabel: "⌘ O")
                OrbitRowDivider()
                OrbitShortcutRow(title: "Open Settings", keyLabel: "⌘ ,")
            }

            OrbitGroupedSection("Window Manager & Clipboard") {
                OrbitShortcutRow(
                    title: "Window Snapping & Layouts",
                    keyLabel: "⌃ ⌥ ← / →",
                    badge: model.windowMgmtConfig.enabled ? "Active" : "Optional",
                    badgeTint: model.windowMgmtConfig.enabled ? OrbitColors.accent(scheme) : OrbitColors.secondaryInk(scheme)
                )
                OrbitRowDivider()
                OrbitShortcutRow(
                    title: "Open Clipboard History",
                    keyLabel: "⌥ ⇧ V",
                    badge: model.clipboard.config.isPaused ? "Paused" : "Active",
                    badgeTint: model.clipboard.config.isPaused ? OrbitColors.warning(scheme) : OrbitColors.accent(scheme)
                )
            }
        }
    }

    // MARK: - Privacy

    private var privacyControls: some View {
        VStack(spacing: 16) {
            OrbitGroupedSection("Local-First Guarantees") {
                OrbitSettingsRow(title: "Account required") {
                    Text("No").foregroundStyle(OrbitColors.secondaryInk(scheme))
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Telemetry by default") {
                    Text("Off").foregroundStyle(OrbitColors.secondaryInk(scheme))
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Clipboard uploads") {
                    Text("Never").foregroundStyle(OrbitColors.secondaryInk(scheme))
                }
            }

            OrbitGroupedSection("System Permissions (Read-Only Check)") {
                ForEach(Array(OrbitPermissionKind.allCases.enumerated()), id: \.element.id) { index, kind in
                    if index > 0 { OrbitRowDivider() }
                    let state = model.permissions.state(for: kind)
                    OrbitSettingsRow(title: kind.displayName, subtitle: kind.rationale) {
                        OrbitPill(
                            title: state == .granted ? "Granted" : (state == .notGranted ? "Not granted" : "Unknown"),
                            tint: state.isGranted ? OrbitColors.accent(scheme) : OrbitColors.secondaryInk(scheme)
                        )
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Refresh permission state") {
                    Button("Re-check Status") { model.refreshPermissions() }
                        .buttonStyle(OrbitSecondaryButtonStyle())
                }
            }
        }
    }

    // MARK: - License

    private var licenseControls: some View {
        VStack(spacing: 16) {
            OrbitGroupedSection("Current Entitlement") {
                OrbitSettingsRow(
                    title: "Effective tier",
                    subtitle: "Evaluated locally through FeatureRegistry with zero account lock-in."
                ) {
                    HStack(spacing: 8) {
                        Text(model.entitlements.tier.rawValue.capitalized)
                            .font(.system(size: 13.5, weight: .semibold))
                        OrbitPill(title: "Active", tint: OrbitColors.accent(scheme))
                    }
                }
                OrbitRowDivider()
                OrbitSettingsRow(
                    title: "Offline license actions",
                    subtitle: "Provider-neutral hook ready for future StoreKit or license-key integration."
                ) {
                    HStack(spacing: 8) {
                        Button("Verify License") {
                            model.verifyLicense()
                        }
                        .buttonStyle(OrbitSecondaryButtonStyle())
                        Button("Restore Purchases") {
                            model.restorePurchases()
                        }
                        .buttonStyle(OrbitGhostButtonStyle())
                    }
                }
                if let msg = model.licenseStatusMessage {
                    OrbitRowDivider()
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 12))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        Text(msg)
                            .font(.system(size: 11.5))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
            }

            OrbitGroupedSection("Orbit Pro Benefits") {
                let benefits: [(String, String, String)] = [
                    ("chart.xyaxis.line", "Extended Historical Analytics", "Longer CPU, memory, and network trends stored safely on your Mac."),
                    ("waveform.path.ecg", "Advanced Process Insights", "Deeper per-process energy impact and wakeup diagnostics."),
                    ("rectangle.split.3x1", "Custom Window Layouts", "Save, rename, and apply unlimited custom screen-zone layouts."),
                    ("doc.on.clipboard", "Advanced Clipboard Management", "Extended retention windows and larger clipboard history caps."),
                    ("internaldrive", "Advanced Disk Analysis", "Faster large-file and cache discovery across user folders."),
                    ("slider.horizontal.3", "Extended Customization", "Extra menu bar display options and layout tuning.")
                ]
                ForEach(Array(benefits.enumerated()), id: \.offset) { index, item in
                    if index > 0 { OrbitRowDivider() }
                    OrbitSettingsRow(title: item.1, subtitle: item.2, symbol: item.0, symbolTint: OrbitColors.primaryIndigo(scheme)) {
                        OrbitPill(title: "Pro", tint: OrbitColors.primaryIndigo(scheme))
                    }
                }
            }
        }
    }

    // MARK: - About & Software Updates

    private var aboutControls: some View {
        VStack(spacing: 16) {
            OrbitGroupedSection("About This Mac") {
                OrbitSettingsRow(title: "Chipset") {
                    Text(model.hostInfo.chipName)
                        .font(OrbitTypography.monoValue)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Memory (RAM)") {
                    Text(OrbitFormat.memoryBytes(model.snapshot.memory.physicalBytes))
                        .font(OrbitTypography.monoValue)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .monospacedDigit()
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Software version") {
                    Text("macOS \(model.hostInfo.osVersion)")
                        .font(OrbitTypography.monoValue)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .monospacedDigit()
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Storage") {
                    let vol = model.snapshot.diskVolume
                    Text(vol.totalBytes > 0
                         ? "\(OrbitFormat.diskBytes(vol.availableBytes)) free of \(OrbitFormat.diskBytes(vol.totalBytes))"
                         : "Unavailable")
                        .font(OrbitTypography.monoValue)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .monospacedDigit()
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Battery health") {
                    let bat = model.snapshot.battery
                    let label: String = {
                        if !bat.hasInternalBattery { return "AC Desktop Power" }
                        if let hp = bat.healthPercent { return String(format: "%.1f%%", hp) }
                        if let maxPct = bat.maxCapacityPercent { return "\(maxPct)%" }
                        return "Unavailable"
                    }()
                    Text(label)
                        .font(OrbitTypography.monoValue)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .monospacedDigit()
                }
            }

            OrbitGroupedSection {
                HStack(spacing: 14) {
                    OrbitMark(size: 48, style: .appBadge)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Orbit").font(.system(size: 16, weight: .bold, design: .rounded))
                        Text("Version \(model.hostInfo.appVersion) (Build \(model.hostInfo.buildNumber))")
                            .font(.system(size: 12))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    }
                    Spacer()
                }
                .padding(16)
            }

            OrbitGroupedSection("Software Updates") {
                OrbitSettingsRow(title: "Update checks", subtitle: "Post-update notices appear beneath the menu bar when a newer build is installed.") {
                    HStack(spacing: 8) {
                        Button("Check…") { model.checkForUpdates() }
                            .buttonStyle(OrbitPrimaryButtonStyle())
                        Button("Release Notes") { model.showReleaseNotes() }
                            .buttonStyle(OrbitSecondaryButtonStyle())
                        Button("Preview") { model.previewUpdateToast() }
                            .buttonStyle(OrbitGhostButtonStyle())
                    }
                }
                if case .idle = model.updateService.checkState {
                    EmptyView()
                } else {
                    OrbitRowDivider()
                    HStack {
                        updateStatusLabel
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Check automatically on launch") {
                    Toggle(
                        "Auto check",
                        isOn: Binding(
                            get: { model.updateService.autoCheckEnabled },
                            set: { model.updateService.setAutoCheck($0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
            }
        }
    }

    @ViewBuilder
    private var updateStatusLabel: some View {
        switch model.updateService.checkState {
        case .idle:
            EmptyView()
        case .checking:
            OrbitLoadingState(label: "Checking for updates…")
        case .upToDate(let ver):
            OrbitPill(title: "Orbit v\(ver) is up to date.", tint: OrbitColors.accent(scheme), systemImage: "checkmark.circle.fill")
        case .updateAvailable(let notice):
            OrbitPill(title: "Update available: v\(notice.version)", tint: OrbitColors.signal(scheme), systemImage: "arrow.down.circle.fill")
        case .feedNotConfigured:
            OrbitPill(title: "Update check unavailable right now.", tint: OrbitColors.secondaryInk(scheme))
        case .failed(let message):
            OrbitPill(title: message, tint: OrbitColors.warning(scheme), systemImage: "exclamationmark.triangle")
        }
    }
}

private struct ThemePreviewTile: View {
    @Environment(\.colorScheme) private var scheme
    let mode: OrbitAppearanceMode
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                previewSwatch
                    .frame(height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: OrbitTheme.Radius.small, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: OrbitTheme.Radius.small, style: .continuous)
                            .stroke(isSelected ? OrbitColors.controlAccent : OrbitColors.hairline(scheme), lineWidth: isSelected ? 2 : 1)
                    }
                HStack(spacing: 5) {
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(OrbitColors.controlAccent)
                    }
                    Text(mode.rawValue)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme))
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mode.rawValue) appearance")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var previewSwatch: some View {
        switch mode {
        case .light:
            swatchBody(canvas: OrbitColors.windowCanvas(.light), card: OrbitColors.cardSurface(.light), accent: OrbitColors.signal(.light))
        case .dark:
            swatchBody(canvas: OrbitColors.windowCanvas(.dark), card: OrbitColors.cardSurface(.dark), accent: OrbitColors.signal(.dark))
        case .system:
            HStack(spacing: 0) {
                swatchBody(canvas: OrbitColors.windowCanvas(.light), card: OrbitColors.cardSurface(.light), accent: OrbitColors.signal(.light))
                swatchBody(canvas: OrbitColors.windowCanvas(.dark), card: OrbitColors.cardSurface(.dark), accent: OrbitColors.signal(.dark))
            }
        }
    }

    private func swatchBody(canvas: Color, card: Color, accent: Color) -> some View {
        ZStack(alignment: .bottomLeading) {
            canvas
            VStack(alignment: .leading, spacing: 4) {
                RoundedRectangle(cornerRadius: 3).fill(accent).frame(width: 24, height: 5)
                RoundedRectangle(cornerRadius: 4).fill(card).frame(height: 14)
            }
            .padding(8)
        }
    }
}
