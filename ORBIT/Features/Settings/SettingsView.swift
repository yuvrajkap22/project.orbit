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
                    HStack(spacing: 2) {
                        ForEach(SettingsCategory.allCases) { category in
                            let isSelected = selection == category
                            Button {
                                withAnimation(tabAnimation) {
                                    selection = category
                                }
                            } label: {
                                Text(category.shortLabel)
                                    .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                                    .foregroundStyle(isSelected ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background {
                                        if isSelected {
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(OrbitColors.groupedSurface(scheme))
                                                .overlay {
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .stroke(OrbitColors.hairline(scheme), lineWidth: 0.75)
                                                }
                                                .shadow(color: .black.opacity(scheme == .dark ? 0.2 : 0.04), radius: 1, y: 0.5)
                                                .matchedGeometryEffect(id: "settingsCategoryPill", in: tabNamespace)
                                        }
                                    }
                                    .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
        case .windowSwitcher: "Switcher"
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
        case .windowSwitcher: "Window Switcher"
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
    @State private var confirmClearHistory = false
    @State private var selectedExcludedBundle: String?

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
                    title: "Launch at login",
                    subtitle: "Automatic start is enabled after installing the signed release build.",
                    symbol: "power",
                    symbolTint: OrbitColors.secondaryInk(scheme)
                ) {
                    OrbitPill(title: "Signed release", tint: OrbitColors.secondaryInk(scheme))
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

            OrbitGroupedSection("Defaults") {
                OrbitSettingsRow(
                    title: "Architecture",
                    subtitle: "Native Apple Silicon (arm64) with zero third-party dependencies."
                ) {
                    Text(model.hostInfo.architecture)
                        .font(OrbitTypography.monoValue)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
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
                    Picker("Animation speed", selection: $animationSpeed) {
                        ForEach(OrbitAnimationSpeed.allCases) { speed in
                            Text(speed.rawValue).tag(speed.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 132)
                }
                OrbitRowDivider()
                OrbitSettingsRow(
                    title: "Motion accessibility",
                    subtitle: "macOS Reduce Motion always overrides this preference."
                ) {
                    Picker("Motion", selection: $motionPreference) {
                        ForEach(OrbitMotionPreference.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 132)
                }
            }

            OrbitGroupedSection("Window Switcher") {
                OrbitSettingsRow(title: "List width") {
                    Picker(
                        "List width",
                        selection: Binding(
                            get: { model.switcherConfig.listWidth },
                            set: { width in
                                var updated = model.switcherConfig
                                updated.listWidth = width
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    ) {
                        ForEach(SwitcherListWidth.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 132)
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
                    subtitle: "Disable to keep CPU, memory, and network hidden behind the ORBIT icon."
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
                    Picker(
                        "Format",
                        selection: Binding(
                            get: { model.menuBarConfig.format },
                            set: { newFormat in
                                var updated = model.menuBarConfig
                                updated.format = newFormat
                                updated.showInlineStats = newFormat != .iconOnly
                                model.updateMenuBarConfig(updated)
                            }
                        )
                    ) {
                        ForEach(MenuBarDisplayFormat.allCases) { fmt in
                            Text(fmt.rawValue).tag(fmt)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 140)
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
                    title: "Enable window switcher hotkey",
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
                        Picker(
                            "Window gap",
                            selection: Binding(
                                get: { model.windowMgmtConfig.windowGapPoints },
                                set: { gap in
                                    var updated = model.windowMgmtConfig
                                    updated.windowGapPoints = gap
                                    model.updateWindowManagementConfig(updated)
                                }
                            )
                        ) {
                            Text("0 pt").tag(0.0)
                            Text("4 pt").tag(4.0)
                            Text("8 pt").tag(8.0)
                            Text("12 pt").tag(12.0)
                            Text("16 pt").tag(16.0)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: 112)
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
                    Picker(
                        "Global shortcut",
                        selection: Binding(
                            get: { model.switcherConfig.hotkeyPreset },
                            set: { preset in
                                var updated = model.switcherConfig
                                updated.hotkeyPreset = preset
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    ) {
                        ForEach(SwitcherHotkeyPreset.allCases) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 146)
                    .disabled(!model.switcherConfig.enableGlobalHotkey)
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
                    Picker(
                        "Default mode",
                        selection: Binding(
                            get: { model.switcherConfig.defaultMode },
                            set: { mode in
                                var updated = model.switcherConfig
                                updated.defaultMode = mode
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    ) {
                        ForEach(SwitcherMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 146)
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Layout style") {
                    Picker(
                        "Layout style",
                        selection: Binding(
                            get: { model.switcherConfig.layout },
                            set: { layout in
                                var updated = model.switcherConfig
                                updated.layout = layout
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    ) {
                        ForEach(SwitcherLayoutStyle.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 146)
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "List width") {
                    Picker(
                        "List width",
                        selection: Binding(
                            get: { model.switcherConfig.listWidth },
                            set: { width in
                                var updated = model.switcherConfig
                                updated.listWidth = width
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    ) {
                        ForEach(SwitcherListWidth.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 146)
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Item spacing") {
                    Picker(
                        "Item spacing",
                        selection: Binding(
                            get: { model.switcherConfig.itemSpacing },
                            set: { spacing in
                                var updated = model.switcherConfig
                                updated.itemSpacing = spacing
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    ) {
                        ForEach(SwitcherItemSpacing.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 146)
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Sorting") {
                    Picker(
                        "Sorting",
                        selection: Binding(
                            get: { model.switcherConfig.sortOrder },
                            set: { order in
                                var updated = model.switcherConfig
                                updated.sortOrder = order
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    ) {
                        ForEach(SwitcherSortOrder.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 162)
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Thumbnail size") {
                    Picker(
                        "Thumbnail size",
                        selection: Binding(
                            get: { model.switcherConfig.thumbnailSize },
                            set: { size in
                                var updated = model.switcherConfig
                                updated.thumbnailSize = size
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    ) {
                        ForEach(SwitcherThumbnailSize.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 146)
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Monitor placement") {
                    Picker(
                        "Monitor placement",
                        selection: Binding(
                            get: { model.switcherConfig.monitorPlacement },
                            set: { place in
                                var updated = model.switcherConfig
                                updated.monitorPlacement = place
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    ) {
                        ForEach(SwitcherMonitorPlacement.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 196)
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
            OrbitGroupedSection("Window Switcher") {
                OrbitShortcutRow(
                    title: "Open Window Switcher / Next",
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

            OrbitGroupedSection("Window Manager & Clipboard (Planned)") {
                OrbitShortcutRow(
                    title: "Window Snapping & Layouts",
                    keyLabel: "⌃ ⌥ ← / →",
                    badge: "Milestone 6",
                    badgeTint: OrbitColors.secondaryInk(scheme)
                )
                OrbitRowDivider()
                OrbitShortcutRow(
                    title: "Open Clipboard History",
                    keyLabel: "⇧ ⌘ V",
                    badge: "Milestone 7",
                    badgeTint: OrbitColors.secondaryInk(scheme)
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
                OrbitRowDivider()
                OrbitSettingsRow(title: "Chip") {
                    Text(model.hostInfo.chipName).foregroundStyle(OrbitColors.secondaryInk(scheme))
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "Cores") {
                    Text(model.hostInfo.topologySummary).foregroundStyle(OrbitColors.secondaryInk(scheme))
                }
                OrbitRowDivider()
                OrbitSettingsRow(title: "macOS") {
                    Text(model.hostInfo.osVersion).foregroundStyle(OrbitColors.secondaryInk(scheme))
                }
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

/// Brand-aligned flat pill dropdown button replacing macOS's default grey/purple `Menu` picker chrome.
private struct OrbitPillMenu<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let label: String
    @ViewBuilder let content: () -> Content

    init(_ label: String, @ViewBuilder content: @escaping () -> Content) {
        self.label = label
        self.content = content
    }

    var body: some View {
        Menu {
            content()
        } label: {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .monospacedDigit()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(OrbitColors.subtleWell(scheme), in: Capsule())
            .overlay {
                Capsule().stroke(OrbitColors.hairline(scheme), lineWidth: 1)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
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
