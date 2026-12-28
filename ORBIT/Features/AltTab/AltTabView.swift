import SwiftUI
import OrbitCore

/// Dedicated `Orbit Bento` sidebar section for **⌥ Tab** switching, animated layout previews,
/// live thumbnails vs app icons, shortcuts, optional `⌘ + Tab` replacement, exclusions, and window snapping.
struct AltTabView: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var layoutNamespace

    private var config: WindowSwitcherConfiguration { model.switcherConfig }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // Header with live status pill, Preview CTA & master enable toggle
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 10) {
                            Text("⌥ Tab")
                                .font(.system(size: 28, weight: .semibold, design: .rounded))
                                .tracking(-0.5)
                                .foregroundStyle(OrbitColors.primaryInk(scheme))

                            Text(config.enableGlobalHotkey ? "Active" : "Off")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(config.enableGlobalHotkey ? OrbitColors.onLimeInk : OrbitColors.secondaryInk(scheme))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(
                                    config.enableGlobalHotkey ? OrbitColors.lime(scheme) : OrbitColors.surfaceMuted(scheme),
                                    in: Capsule()
                                )
                        }
                        Text("Hold \(config.hotkeyPreset.displayName) to cycle apps or windows, release to switch immediately.")
                            .font(.system(size: 12))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    }

                    Spacer()

                    Button {
                        model.previewSwitcherOverlay(mode: config.defaultMode)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text("Preview")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(OrbitColors.primaryIndigo(scheme), in: Capsule())
                    }
                    .buttonStyle(BentoPressStyle(reduceMotion: reduceMotion))
                    .disabled(!config.enableGlobalHotkey)
                    .opacity(config.enableGlobalHotkey ? 1.0 : 0.55)

                    Toggle(
                        "Enable ⌥ Tab",
                        isOn: Binding(
                            get: { config.enableGlobalHotkey },
                            set: { enabled in
                                var updated = config
                                updated.enableGlobalHotkey = enabled
                                model.updateSwitcherConfig(updated)
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(OrbitColors.primaryIndigo(scheme))
                }

                // Animated Layout Style Preview Picker (`Strip`, `Grid`, `List`)
                bentoSection("Layout Preview") {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            ForEach(SwitcherLayoutStyle.allCases) { style in
                                AltTabLayoutPreviewCard(
                                    style: style,
                                    isSelected: config.layout == style,
                                    showThumbnails: config.showWindowThumbnails,
                                    reduceMotion: reduceMotion,
                                    namespace: layoutNamespace
                                ) {
                                    let action = {
                                        var updated = config
                                        updated.layout = style
                                        model.updateSwitcherConfig(updated)
                                    }
                                    if reduceMotion { action() }
                                    else { withAnimation(.spring(response: 0.24, dampingFraction: 0.84), action) }
                                }
                            }
                        }

                        // Preview content mode: Live Thumbnails vs App Icons Only
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Card preview style")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                                Text(config.showWindowThumbnails
                                     ? "Captures live window previews (uses Screen Recording)."
                                     : "Zero capture overhead — shows crisp app icons only.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            }
                            Spacer()
                            Picker(
                                "Card preview style",
                                selection: Binding(
                                    get: { config.showWindowThumbnails },
                                    set: { show in
                                        var updated = config
                                        updated.showWindowThumbnails = show
                                        model.updateSwitcherConfig(updated)
                                    }
                                )
                            ) {
                                Text("App icons").tag(false)
                                Text("Live thumbnails").tag(true)
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 224)
                        }

                        if config.showWindowThumbnails && !model.permissions.screenRecording.isGranted {
                            HStack(spacing: 10) {
                                OrbitPill(title: "Screen Recording needed for live thumbnails", tint: OrbitColors.warning(scheme), systemImage: "lock.shield")
                                Spacer()
                                Button("Open Settings…") {
                                    PermissionCheckService.requestScreenRecording()
                                }
                                .buttonStyle(OrbitSecondaryButtonStyle())
                                Button("Re-check") { model.refreshPermissions() }
                                    .buttonStyle(OrbitGhostButtonStyle())
                            }
                        }
                    }
                }

                // Shortcuts & Behavior
                bentoSection("Shortcuts & Behavior") {
                    VStack(spacing: 0) {
                        OrbitSettingsRow(
                            title: "Activation hotkey",
                            subtitle: "Hold to cycle, release to switch immediately."
                        ) {
                            HStack(spacing: 8) {
                                HotkeyRecorderButton(selectedPreset: config.hotkeyPreset) { preset in
                                    var updated = config
                                    updated.hotkeyPreset = preset
                                    model.updateSwitcherConfig(updated)
                                }

                                altTabPillMenu(config.hotkeyPreset.displayName) {
                                    ForEach(SwitcherHotkeyPreset.allCases) { preset in
                                        Button(preset.displayName) {
                                            var updated = config
                                            updated.hotkeyPreset = preset
                                            model.updateSwitcherConfig(updated)
                                        }
                                    }
                                }
                            }
                        }
                        if case .conflict(let preset, _) = model.hotkeyStatus {
                            OrbitRowDivider()
                            HStack {
                                OrbitPill(
                                    title: "\(preset.displayName) is in use by another app — pick another shortcut.",
                                    tint: OrbitColors.warning(scheme),
                                    systemImage: "exclamationmark.triangle"
                                )
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                        }

                        OrbitRowDivider()
                        OrbitSettingsRow(
                            title: "Replace system ⌘ + Tab",
                            subtitle: "Optional Accessibility tap so Orbit takes over ⌘ + Tab cleanly."
                        ) {
                            Toggle(
                                "Replace system ⌘ + Tab",
                                isOn: Binding(
                                    get: { config.replaceCommandTab },
                                    set: { value in
                                        var updated = config
                                        updated.replaceCommandTab = value
                                        model.updateSwitcherConfig(updated)
                                    }
                                )
                            )
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .tint(OrbitColors.primaryIndigo(scheme))
                        }

                        if config.replaceCommandTab && !model.permissions.accessibility.isGranted {
                            OrbitRowDivider()
                            HStack(spacing: 10) {
                                OrbitPill(title: "Waiting for Accessibility permission", tint: OrbitColors.warning(scheme), systemImage: "lock.shield")
                                Spacer()
                                Button("Open Settings…") {
                                    PermissionCheckService.requestAccessibility()
                                }
                                .buttonStyle(OrbitSecondaryButtonStyle())
                                Button("Re-check") { model.refreshPermissions() }
                                    .buttonStyle(OrbitGhostButtonStyle())
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                        }

                        OrbitRowDivider()
                        OrbitSettingsRow(title: "Default mode") {
                            altTabPillMenu(config.defaultMode.rawValue) {
                                ForEach(SwitcherMode.allCases) { mode in
                                    Button(mode.rawValue) {
                                        var updated = config
                                        updated.defaultMode = mode
                                        model.updateSwitcherConfig(updated)
                                    }
                                }
                            }
                        }

                        OrbitRowDivider()
                        OrbitSettingsRow(title: "Sort order") {
                            altTabPillMenu(config.sortOrder.rawValue) {
                                ForEach(SwitcherSortOrder.allCases) { order in
                                    Button(order.rawValue) {
                                        var updated = config
                                        updated.sortOrder = order
                                        model.updateSwitcherConfig(updated)
                                    }
                                }
                            }
                        }

                        OrbitRowDivider()
                        OrbitSettingsRow(title: "Show on display") {
                            altTabPillMenu(config.monitorPlacement.rawValue) {
                                ForEach(SwitcherMonitorPlacement.allCases) { place in
                                    Button(place.rawValue) {
                                        var updated = config
                                        updated.monitorPlacement = place
                                        model.updateSwitcherConfig(updated)
                                    }
                                }
                            }
                        }

                        OrbitRowDivider()
                        OrbitSettingsRow(title: "Include windows on other Spaces") {
                            Toggle(
                                "Other Spaces",
                                isOn: Binding(
                                    get: { config.includeOffScreenWindows },
                                    set: { value in
                                        var updated = config
                                        updated.includeOffScreenWindows = value
                                        model.updateSwitcherConfig(updated)
                                    }
                                )
                            )
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .tint(OrbitColors.primaryIndigo(scheme))
                        }

                        OrbitRowDivider()
                        OrbitSettingsRow(title: "Thumbnail size") {
                            altTabPillMenu(config.thumbnailSize.rawValue) {
                                ForEach(SwitcherThumbnailSize.allCases) { size in
                                    Button(size.rawValue) {
                                        var updated = config
                                        updated.thumbnailSize = size
                                        model.updateSwitcherConfig(updated)
                                    }
                                }
                            }
                        }

                        OrbitRowDivider()
                        OrbitSettingsRow(title: "Item spacing") {
                            altTabPillMenu(config.itemSpacing.rawValue) {
                                ForEach(SwitcherItemSpacing.allCases) { spacing in
                                    Button(spacing.rawValue) {
                                        var updated = config
                                        updated.itemSpacing = spacing
                                        model.updateSwitcherConfig(updated)
                                    }
                                }
                            }
                        }
                    }
                }

                // Excluded Apps
                bentoSection("Excluded Apps") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Orbit always hides itself from the switcher automatically.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            Spacer()
                            Menu {
                                let candidates = model.applications.compactMap { app -> (String, String)? in
                                    guard let bid = app.bundleIdentifier,
                                          !config.excludedBundleIdentifiers.contains(bid) else { return nil }
                                    return (app.name, bid)
                                }
                                if candidates.isEmpty {
                                    Text("All running apps already excluded")
                                } else {
                                    ForEach(candidates, id: \.1) { name, bid in
                                        Button(name) {
                                            var updated = config
                                            updated.toggleExclusion(bundleIdentifier: bid)
                                            model.updateSwitcherConfig(updated)
                                        }
                                    }
                                }
                            } label: {
                                Text("+ Add app")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(OrbitColors.primaryIndigo(scheme))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 5)
                                    .background(OrbitColors.primaryIndigo(scheme).opacity(0.12), in: Capsule())
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                        }

                        if config.excludedBundleIdentifiers.isEmpty {
                            Text("No apps excluded.")
                                .font(.system(size: 12))
                                .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                .padding(.vertical, 8)
                        } else {
                            FlowWrapChips(items: config.excludedBundleIdentifiers) { bid in
                                var updated = config
                                updated.toggleExclusion(bundleIdentifier: bid)
                                model.updateSwitcherConfig(updated)
                            }
                        }
                    }
                }
            }
            .padding(8)
        }
        .onAppear {
            model.refreshPermissions()
        }
    }

    private func bentoSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                .padding(.horizontal, 4)

            content()
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(OrbitColors.cardSurface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(OrbitColors.hairline(scheme), lineWidth: 1)
                }
        }
    }

    private func altTabPillMenu<Content: View>(_ label: String, @ViewBuilder content: @escaping () -> Content) -> some View {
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

private struct AltTabLayoutPreviewCard: View {
    @Environment(\.colorScheme) private var scheme
    @State private var activeIndex = 1
    let style: SwitcherLayoutStyle
    let isSelected: Bool
    let showThumbnails: Bool
    let reduceMotion: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    private var title: String {
        switch style {
        case .horizontalStrip: "Horizontal Strip"
        case .grid: "Compact Grid"
        case .compactList: "Vertical List"
        }
    }

    private var subtitle: String {
        switch style {
        case .horizontalStrip: "Classic macOS row"
        case .grid: "Multi-window overview"
        case .compactList: "Fast keyboard stack"
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                // Mini animated mockup
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(OrbitColors.subtleWell(scheme))

                    Group {
                        switch style {
                        case .horizontalStrip:
                            HStack(spacing: 6) {
                                ForEach(0..<4, id: \.self) { idx in
                                    miniTile(selected: idx == activeIndex, width: 32, height: showThumbnails ? 28 : 22)
                                }
                            }
                        case .grid:
                            VStack(spacing: 5) {
                                HStack(spacing: 6) {
                                    miniTile(selected: activeIndex == 0, width: 42, height: showThumbnails ? 24 : 18)
                                    miniTile(selected: activeIndex == 1, width: 42, height: showThumbnails ? 24 : 18)
                                }
                                HStack(spacing: 6) {
                                    miniTile(selected: activeIndex == 2, width: 42, height: showThumbnails ? 24 : 18)
                                    miniTile(selected: activeIndex == 3, width: 42, height: showThumbnails ? 24 : 18)
                                }
                            }
                        case .compactList:
                            VStack(spacing: 4) {
                                ForEach(0..<3, id: \.self) { idx in
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(idx == (activeIndex % 3) ? OrbitColors.primaryIndigo(scheme) : OrbitColors.surfaceMuted(scheme))
                                        .frame(width: 108, height: 14)
                                }
                            }
                        }
                    }
                    .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82), value: activeIndex)
                }
                .frame(height: 82)

                HStack {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    }
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(OrbitColors.primaryIndigo(scheme))
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .background(OrbitColors.cardSurface(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(OrbitColors.primaryIndigo(scheme), lineWidth: 1.8)
                        .matchedGeometryEffect(id: "altTabSelectedLayout", in: namespace)
                } else {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(OrbitColors.hairline(scheme), lineWidth: 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering && !reduceMotion {
                activeIndex = (activeIndex + 1) % 4
            }
        }
    }

    private func miniTile(selected: Bool, width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(selected ? OrbitColors.primaryIndigo(scheme) : OrbitColors.surfaceMuted(scheme))
            .frame(width: width, height: height)
            .scaleEffect(selected && !reduceMotion ? 1.07 : 1.0)
    }
}

private struct HotkeyRecorderButton: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isRecording = false
    @State private var feedback: String?
    @State private var monitor: Any?

    let selectedPreset: SwitcherHotkeyPreset
    let onSelect: (SwitcherHotkeyPreset) -> Void

    var body: some View {
        Button {
            if isRecording {
                stopRecording()
            } else {
                startRecording()
            }
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(isRecording ? OrbitColors.danger(scheme) : OrbitColors.primaryIndigo(scheme))
                    .frame(width: 6.5, height: 6.5)
                Text(isRecording ? (feedback ?? "Press chord…") : "Record")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(isRecording ? OrbitColors.primaryInk(scheme) : OrbitColors.primaryIndigo(scheme))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                isRecording
                    ? OrbitColors.primaryIndigo(scheme).opacity(0.16)
                    : OrbitColors.primaryIndigo(scheme).opacity(0.10),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(
                    isRecording ? OrbitColors.primaryIndigo(scheme) : .clear,
                    lineWidth: 1.25
                )
            }
        }
        .buttonStyle(.plain)
        .help("Press a supported chord (e.g. ⌥ Tab, ⌥ Space, ⌃ Tab, ⌃ Space, ⇧ ⌘ Space). Esc cancels.")
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        stopRecording()
        feedback = nil
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Escape cancels recording
                stopRecording()
                return nil
            }
            let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
            let matched: SwitcherHotkeyPreset? = switch (event.keyCode, mods) {
            case (48, .option): .optionTab
            case (49, .option): .optionSpace
            case (48, .control): .controlTab
            case (49, .control): .controlSpace
            case (49, [.command, .shift]): .commandShiftSpace
            default: nil
            }
            if let matched {
                onSelect(matched)
                stopRecording()
            } else {
                feedback = "Use ⌥/⌃ + Tab or Space"
            }
            return nil
        }
    }

    private func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        isRecording = false
        feedback = nil
    }
}

private struct FlowWrapChips: View {
    @Environment(\.colorScheme) private var scheme
    let items: [String]
    let onRemove: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 8)], spacing: 8) {
            ForEach(items, id: \.self) { bid in
                HStack(spacing: 6) {
                    Text(bid)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 4)
                    Button {
                        onRemove(bid)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(OrbitColors.subtleWell(scheme), in: Capsule())
            }
        }
    }
}
