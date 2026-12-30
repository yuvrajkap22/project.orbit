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
        OrbitMotion.resolve(
            systemReduceMotion: systemReduceMotion,
            preferenceRaw: motionPreference,
            speedRaw: animationSpeedRaw,
            kind: .quick
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                OrbitPageHeader(
                    title: selection.pageTitle,
                    subtitle: "Local preferences for Orbit on this Mac."
                )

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
                                    .font(OrbitTypography.caption.weight(isSelected ? .semibold : .medium))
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
    case windowSnapping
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
        case .windowSnapping: "Window Snapping"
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
        case .windowSnapping: "Window Snapping"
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
            case .windowSnapping: windowSnappingControls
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
                        .font(OrbitTypography.caption)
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
                    .font(OrbitTypography.caption)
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
                OrbitRowDivider()
                OrbitSettingsRow(
                    title: "Show battery percentage",
                    subtitle: "Turn off to display only the battery icon in the menu bar.",
                    symbol: "battery.100percent",
                    symbolTint: OrbitColors.primaryIndigo(scheme)
                ) {
                    Toggle(
                        "Show battery percentage",
                        isOn: Binding(
                            get: { model.menuBarConfig.showBatteryPercentage },
                            set: { value in
                                var updated = model.menuBarConfig
                                updated.showBatteryPercentage = value
                                model.updateMenuBarConfig(updated)
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(OrbitColors.primaryIndigo(scheme))
                    .disabled(
                        !model.menuBarConfig.showInlineStats
                            || model.menuBarConfig.format == .iconOnly
                            || !model.menuBarConfig.enabledWidgets.contains(.battery)
                    )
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
                                Image(systemName: "chevron.up").font(.system(size: OrbitIconScale.small, weight: .semibold))
                            }
                            .buttonStyle(.borderless)
                            .disabled(index == 0)

                            Button {
                                var updated = model.menuBarConfig
                                updated.moveWidget(at: index, offset: 1)
                                model.updateMenuBarConfig(updated)
                            } label: {
                                Image(systemName: "chevron.down").font(.system(size: OrbitIconScale.small, weight: .semibold))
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
                        .font(OrbitTypography.caption)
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
                        .font(OrbitTypography.body)
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                    Spacer()
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: OrbitIconScale.regular))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .help("Excluded apps are hidden from the window switcher.")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                OrbitRowDivider()

                if model.switcherConfig.excludedBundleIdentifiers.isEmpty {
                    Text("No apps excluded.")
                        .font(OrbitTypography.caption)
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
                            .font(.system(size: OrbitIconScale.regular, weight: .semibold))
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
                            .font(.system(size: OrbitIconScale.regular, weight: .semibold))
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

    // MARK: - Window Snapping

    private var windowSnappingControls: some View {
        VStack(spacing: 16) {
            OrbitGroupedSection("Window Snapping") {
                OrbitSettingsRow(
                    title: "Enable window snapping & layouts",
                    subtitle: "Uses macOS Accessibility to snap the last active app's window via global hotkeys, the menu bar popover, or buttons below."
                ) {
                    Toggle(
                        "Enable window snapping",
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
                    if !model.permissions.accessibility.isGranted {
                        OrbitSettingsRow(
                            title: "Accessibility permission required",
                            subtitle: "Grant Accessibility so Orbit can move and snap the last active app's window."
                        ) {
                            Button("Open Accessibility Settings") {
                                PermissionCheckService.requestAccessibility()
                            }
                            .buttonStyle(OrbitSecondaryButtonStyle())
                        }
                        OrbitRowDivider()
                    }
                    OrbitSettingsRow(
                        title: "Target app",
                        subtitle: model.lastActiveTargetAppName != nil
                            ? "Quick snap buttons move this app's focused window on its current display."
                            : "Switch to another app first so Orbit knows which window to snap."
                    ) {
                        Text(model.lastActiveTargetAppName ?? "None yet")
                            .font(OrbitTypography.caption.weight(.semibold))
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(OrbitColors.subtleWell(scheme), in: Capsule())
                    }
                    if let feedback = model.windowMgmtFeedback {
                        OrbitRowDivider()
                        HStack(spacing: 8) {
                            Image(systemName: "info.circle")
                                .font(.system(size: OrbitIconScale.regular))
                                .foregroundStyle(OrbitColors.warning(scheme))
                            Text(feedback)
                                .font(OrbitTypography.caption)
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            Spacer()
                            Button {
                                model.windowMgmtFeedback = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: OrbitIconScale.small, weight: .semibold))
                                    .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Dismiss message")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }
                    OrbitRowDivider()
                    OrbitSettingsRow(
                        title: "Global snap hotkeys",
                        subtitle: "Snap the active window from anywhere while Orbit is running in the menu bar."
                    ) {
                        Toggle(
                            "Global snap hotkeys",
                            isOn: Binding(
                                get: { model.windowMgmtConfig.hotkeysEnabled },
                                set: { enabled in
                                    var updated = model.windowMgmtConfig
                                    updated.hotkeysEnabled = enabled
                                    model.updateWindowManagementConfig(updated)
                                }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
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
                        Text("Quick snap last active window")
                            .font(OrbitTypography.caption.weight(.medium))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], spacing: 8) {
                            ForEach(WindowSnapAction.allCases) { action in
                                QuickSnapTileButton(action: action) {
                                    model.snapFrontmostWindow(action)
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }

            if model.windowMgmtConfig.enabled && model.windowMgmtConfig.hotkeysEnabled {
                OrbitGroupedSection("Snap Shortcuts") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Press a shortcut with ⌃, ⌥, or ⌘ to bind. Esc cancels, Delete clears.")
                                .font(OrbitTypography.caption)
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            Spacer()
                            Button("Reset Defaults") {
                                var updated = model.windowMgmtConfig
                                updated.snapHotkeys = WindowSnapHotkeyBinding.defaultRawBindings
                                model.updateWindowManagementConfig(updated)
                            }
                            .buttonStyle(OrbitGhostButtonStyle())
                        }
                        ForEach([WindowSnapAction.leftHalf, .rightHalf, .topHalf, .bottomHalf, .maximize, .center]) { action in
                            HStack(spacing: 8) {
                                Text(action.rawValue)
                                    .font(OrbitTypography.caption.weight(.medium))
                                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                                Spacer()
                                if let status = model.snapHotkeyStatuses[action] {
                                    switch status {
                                    case .conflict:
                                        OrbitPill(title: "In use", tint: OrbitColors.warning(scheme), systemImage: "exclamationmark.triangle")
                                    case .conflictWithSwitcher:
                                        OrbitPill(title: "Clashes w/ ⌥ Tab", tint: OrbitColors.warning(scheme), systemImage: "exclamationmark.triangle")
                                    case .conflictWithQuickPaste:
                                        OrbitPill(title: "Clashes w/ Quick-Paste", tint: OrbitColors.warning(scheme), systemImage: "exclamationmark.triangle")
                                    case .duplicate(_, let other):
                                        OrbitPill(title: "Same as \(other.rawValue)", tint: OrbitColors.warning(scheme), systemImage: "exclamationmark.triangle")
                                    case .active, .disabled:
                                        EmptyView()
                                    }
                                }
                                SnapHotkeyRecorderButton(
                                    binding: model.windowMgmtConfig.binding(for: action),
                                    onSelect: { newBinding in
                                        var updated = model.windowMgmtConfig
                                        updated.setBinding(newBinding, for: action)
                                        model.updateWindowManagementConfig(updated)
                                    },
                                    onRecordingChanged: { recording in
                                        model.setSnapHotkeysSuspended(recording)
                                    }
                                )
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .padding(16)
                }
            }

            if model.windowMgmtConfig.enabled {
                OrbitGroupedSection("Saved & Preset Layouts") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            HStack(spacing: 6) {
                                Text("Layouts")
                                    .font(OrbitTypography.captionMedium)
                                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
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
                                        .font(OrbitTypography.body.weight(.medium))
                                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                                    Text("\(OrbitFormat.count(layout.zones.count, singular: "zone"))\(layout.isBuiltIn ? " · Preset" : " · Custom")")
                                        .font(OrbitTypography.caption)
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
                                            .font(.system(size: OrbitIconScale.small))
                                            .foregroundStyle(OrbitColors.danger(scheme))
                                    }
                                    .buttonStyle(.borderless)
                                    .help("Delete custom layout")
                                    .accessibilityLabel("Delete \(layout.name)")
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
                ForEach([WindowSnapAction.leftHalf, .rightHalf, .topHalf, .bottomHalf, .maximize]) { action in
                    let binding = model.windowMgmtConfig.binding(for: action)
                    let status = model.snapHotkeyStatuses[action]
                    let badgeInfo: (String, Color) = {
                        if !model.windowMgmtConfig.enabled || !model.windowMgmtConfig.hotkeysEnabled || binding == nil {
                            return ("Off", OrbitColors.secondaryInk(scheme))
                        }
                        if !model.permissions.accessibility.isGranted {
                            return ("Needs Accessibility", OrbitColors.warning(scheme))
                        }
                        switch status {
                        case .active: return ("Active", OrbitColors.accent(scheme))
                        case .conflict, .conflictWithSwitcher, .conflictWithQuickPaste, .duplicate: return ("Conflict", OrbitColors.warning(scheme))
                        case .disabled, .none: return ("Off", OrbitColors.secondaryInk(scheme))
                        }
                    }()
                    OrbitShortcutRow(
                        title: "Snap \(action.rawValue)",
                        keyLabel: binding?.displayName ?? "None",
                        badge: badgeInfo.0,
                        badgeTint: badgeInfo.1
                    )
                    OrbitRowDivider()
                }
                OrbitShortcutRow(
                    title: "Quick-Paste Clipboard Overlay",
                    keyLabel: model.clipboard.config.quickPasteEnabled
                        ? (model.clipboard.config.quickPasteHotkey?.displayName ?? "None")
                        : "Off",
                    badge: {
                        switch model.quickPasteStatus {
                        case .active: return "Active"
                        case .conflict, .conflictWithSwitcher, .conflictWithWindowSnap: return "Conflict"
                        case .disabled: return "Off"
                        }
                    }(),
                    badgeTint: {
                        switch model.quickPasteStatus {
                        case .active: return OrbitColors.accent(scheme)
                        case .conflict, .conflictWithSwitcher, .conflictWithWindowSnap: return OrbitColors.warning(scheme)
                        case .disabled: return OrbitColors.secondaryInk(scheme)
                        }
                    }()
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

            OrbitGroupedSection("System Permissions") {
                ForEach(Array(OrbitPermissionKind.allCases.enumerated()), id: \.element.id) { index, kind in
                    if index > 0 { OrbitRowDivider() }
                    let state = model.permissions.state(for: kind)
                    OrbitSettingsRow(title: kind.displayName, subtitle: kind.rationale) {
                        HStack(spacing: 8) {
                            OrbitPill(
                                title: state == .granted ? "Granted" : (state == .notGranted ? "Not granted" : "Unknown"),
                                tint: state.isGranted ? OrbitColors.accent(scheme) : OrbitColors.secondaryInk(scheme)
                            )
                            if !state.isGranted {
                                Button("Grant Access") {
                                    switch kind {
                                    case .accessibility:
                                        PermissionCheckService.requestAccessibility()
                                    case .screenRecording:
                                        PermissionCheckService.requestScreenRecording()
                                    }
                                }
                                .buttonStyle(OrbitSecondaryButtonStyle())
                                .accessibilityLabel("Grant \(kind.displayName) permission in System Settings")
                            }
                        }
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
            OrbitGroupedSection("Current Plan") {
                OrbitSettingsRow(
                    title: "Orbit Free",
                    subtitle: "Everything in Orbit today is completely free, local-first, and requires no account."
                ) {
                    OrbitPill(title: "Active", tint: OrbitColors.accent(scheme))
                }
                OrbitRowDivider()
                OrbitSettingsRow(
                    title: "Orbit Pro",
                    subtitle: "We're building optional Pro features as a future one-time upgrade — no forced subscriptions."
                ) {
                    OrbitPill(title: "Coming soon", tint: OrbitColors.primaryIndigo(scheme))
                }
            }

            OrbitGroupedSection("Upcoming Pro Features") {
                let benefits: [(String, String, String)] = [
                    ("bolt.fill", "Wattage & Drain Estimates", "Estimated per-app battery impact based on Energy Impact metrics."),
                    ("rectangle.split.3x1", "Custom Layouts & App Rules", "Visual zone editor, named workspace presets, and one-hotkey launch rules."),
                    ("chart.xyaxis.line", "Long-Term Hardware History", "30- to 365-day CPU, RAM, thermal, and network logs stored locally."),
                    ("doc.on.clipboard", "Power Clipboard & Snippets", "Unlimited history, pinned collections, quick-paste overlay, and text snippets."),
                    ("internaldrive", "Deep Disk & Dev Cache Cleaner", "Treemap visualization plus safe Xcode, npm, Docker, and Brew cache cleanup."),
                    ("slider.horizontal.3", "Menu Bar Profiles & Automation", "Auto-switch widgets, themes, and keep-awake rules by power source or app.")
                ]
                ForEach(Array(benefits.enumerated()), id: \.offset) { index, item in
                    if index > 0 { OrbitRowDivider() }
                    OrbitSettingsRow(title: item.1, subtitle: item.2, symbol: item.0, symbolTint: OrbitColors.primaryIndigo(scheme)) {
                        OrbitPill(title: "Coming soon", tint: OrbitColors.primaryIndigo(scheme))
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
                        Text("Orbit").font(OrbitTypography.section.weight(.bold))
                        Text("Version \(model.hostInfo.appVersion) (Build \(model.hostInfo.buildNumber))")
                            .font(OrbitTypography.caption)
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
                            .font(.system(size: OrbitIconScale.small))
                            .foregroundStyle(OrbitColors.controlAccent)
                    }
                    Text(mode.rawValue)
                        .font(OrbitTypography.caption.weight(isSelected ? .semibold : .medium))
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

private struct QuickSnapTileButton: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var isHovering = false
    let action: WindowSnapAction
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 5) {
                Image(systemName: action.symbol)
                    .font(.system(size: OrbitIconScale.small))
                    .foregroundStyle(isHovering ? OrbitColors.primaryIndigo(scheme) : OrbitColors.secondaryInk(scheme))
                Text(action.rawValue)
                    .font(OrbitTypography.caption.weight(.medium))
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6.5)
            .background(
                isHovering ? OrbitColors.primaryTint(scheme).opacity(0.75) : OrbitColors.subtleWell(scheme),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isHovering ? OrbitColors.primaryIndigo(scheme).opacity(0.35) : .clear, lineWidth: 1)
            }
        }
        .buttonStyle(QuickSnapPressStyle(reduceMotion: systemReduceMotion))
        .onHover { hovering in
            if systemReduceMotion {
                isHovering = hovering
            } else {
                withAnimation(OrbitMotion.resolve(systemReduceMotion: systemReduceMotion, kind: .quick)) {
                    isHovering = hovering
                }
            }
        }
    }
}

private struct QuickSnapPressStyle: ButtonStyle {
    let reduceMotion: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1.0)
            .animation(OrbitMotion.resolve(systemReduceMotion: reduceMotion, kind: .quick), value: configuration.isPressed)
    }
}

private struct SnapHotkeyRecorderButton: View {
    @Environment(\.colorScheme) private var scheme
    let binding: WindowSnapHotkeyBinding?
    let onSelect: (WindowSnapHotkeyBinding?) -> Void
    var onRecordingChanged: (Bool) -> Void = { _ in }

    @State private var isRecording = false
    @State private var feedback: String?
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            if let feedback {
                Text(feedback)
                    .font(OrbitTypography.caption.weight(.medium))
                    .foregroundStyle(OrbitColors.warning(scheme))
            }
            if binding != nil && !isRecording {
                Button {
                    onSelect(nil)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: OrbitIconScale.small))
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                }
                .buttonStyle(.plain)
                .help("Clear shortcut")
                .accessibilityLabel("Clear shortcut")
            }
            Button {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording()
                }
            } label: {
                Text(isRecording ? "Press keys…" : (binding?.displayName ?? "Record"))
                    .font(OrbitTypography.mono.weight(.semibold))
                    .foregroundStyle(isRecording ? OrbitColors.primaryIndigo(scheme) : (binding != nil ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme)))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(
                        isRecording ? OrbitColors.primaryTint(scheme) : OrbitColors.subtleWell(scheme),
                        in: Capsule()
                    )
                    .overlay {
                        Capsule().strokeBorder(
                            isRecording ? OrbitColors.primaryIndigo(scheme) : OrbitColors.hairline(scheme),
                            lineWidth: 1
                        )
                    }
            }
            .buttonStyle(.plain)
            .help("Press a shortcut using ⌃, ⌥, or ⌘. Esc cancels, Delete clears.")
        }
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        stopRecording()
        feedback = nil
        isRecording = true
        onRecordingChanged(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Escape cancels
                stopRecording()
                return nil
            }
            if event.keyCode == 51 { // Delete clears
                onSelect(nil)
                stopRecording()
                return nil
            }
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard flags.contains(.control) || flags.contains(.option) || flags.contains(.command) else {
                feedback = "Hold ⌃, ⌥, or ⌘"
                return nil
            }
            var carbonMods: UInt32 = 0
            if flags.contains(.command) { carbonMods |= 256 }
            if flags.contains(.shift) { carbonMods |= 512 }
            if flags.contains(.option) { carbonMods |= 2048 }
            if flags.contains(.control) { carbonMods |= 4096 }

            let keyCode = UInt32(event.keyCode)
            let label = WindowSnapHotkeyBinding.formatDisplayName(
                keyCode: keyCode,
                carbonModifiers: carbonMods,
                keyLabel: event.charactersIgnoringModifiers
            )
            onSelect(WindowSnapHotkeyBinding(keyCode: keyCode, carbonModifiers: carbonMods, displayName: label))
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        let wasRecording = isRecording
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        isRecording = false
        feedback = nil
        if wasRecording {
            onRecordingChanged(false)
        }
    }
}
