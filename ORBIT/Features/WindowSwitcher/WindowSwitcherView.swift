import SwiftUI
import AppKit
import OrbitCore

struct WindowSwitcherView: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""

    private var matchingApps: [SwitchableApplication] {
        model.applications.filter {
            query.isEmpty
                || $0.name.localizedCaseInsensitiveContains(query)
                || ($0.bundleIdentifier?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private var matchingWindows: [DiscoveredWindow] {
        let excluded = Set(model.switcherConfig.excludedBundleIdentifiers)
        let sorted = SwitcherLogic.filterAndSortWindows(
            model.discoveredWindows.map(\.descriptor),
            query: query,
            sortOrder: model.switcherConfig.sortOrder,
            excludedBundleIDs: excluded
        )
        let byID = Dictionary(uniqueKeysWithValues: model.discoveredWindows.map { ($0.id, $0) })
        return sorted.compactMap { desc in
            guard let original = byID[desc.id] else { return nil }
            return DiscoveredWindow(descriptor: desc, appIcon: original.appIcon)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Clean native macOS header — generous breathing room, zero cramped labels
            HStack(alignment: .center, spacing: 14) {
                OrbitSectionHeader(
                    title: "Window Switcher",
                    detail: "Hold \(triggerGlyph), tap \(cycleKeyLabel) to cycle, and release \(triggerGlyph) to switch immediately."
                )

                Spacer(minLength: 16)

                Picker("View mode", selection: $model.switcherMode) {
                    ForEach(SwitcherMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 204)

                Button {
                    model.previewSwitcherOverlay(mode: model.switcherMode)
                } label: {
                    Label("Preview", systemImage: "rectangle.on.rectangle")
                        .lineLimit(1)
                }
                .buttonStyle(OrbitSecondaryButtonStyle())
                .fixedSize()
                .help("Open an interactive preview of the switcher overlay")
            }

            // Compact grouped status + search strip
            OrbitGroupedSection {
                HStack(spacing: 10) {
                    hotkeyBadge
                    commandTabBadge
                    Spacer(minLength: 8)
                    Text("\(OrbitFormat.count(model.switcherMode == .applications ? matchingApps.count : matchingWindows.count, singular: model.switcherMode == .applications ? "app" : "window"))")
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        .monospacedDigit()

                    Button {
                        model.refreshWindows()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .help("Refresh windows and thumbnails")
                    .accessibilityLabel("Refresh windows")

                    Button {
                        model.selectedSection = .settings
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .help("Configure switcher in Settings")
                    .accessibilityLabel("Configure Window Switcher")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)

                OrbitRowDivider()

                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13))
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    TextField(
                        model.switcherMode == .applications ? "Search running applications…" : "Search open windows…",
                        text: $query
                    )
                    .textFieldStyle(.plain)
                    .font(OrbitTypography.body)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear search")
                    }
                    OrbitKeycap(label: "⌥ S")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }

            if !model.permissions.screenRecording.isGranted || (model.switcherMode == .windows && !model.permissions.accessibility.isGranted) {
                PermissionCards(snapshot: model.permissions) {
                    model.refreshPermissions()
                    model.refreshWindows()
                }
            }

            if model.switcherMode == .applications {
                if matchingApps.isEmpty {
                    OrbitEmptyState(
                        symbol: "app.dashed",
                        title: "No matching applications",
                        message: "No running regular applications match “\(query)”."
                    )
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 224), spacing: 14)], spacing: 14) {
                            ForEach(matchingApps) { app in
                                ApplicationTile(
                                    app: app,
                                    thumbnail: model.switcherOverlay.primaryThumbnail(for: app),
                                    windowCount: model.switcherOverlay.windowCount(for: app)
                                ) {
                                    model.activate(app)
                                }
                                .contextMenu {
                                    Button("Switch to App") { model.activate(app) }
                                    if let bid = app.bundleIdentifier {
                                        Divider()
                                        Button("Exclude from Switcher") {
                                            var updated = model.switcherConfig
                                            updated.toggleExclusion(bundleIdentifier: bid)
                                            model.updateSwitcherConfig(updated)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            } else {
                if matchingWindows.isEmpty {
                    OrbitEmptyState(
                        symbol: "macwindow",
                        title: "No matching windows",
                        message: query.isEmpty
                            ? "Open another application window to see it listed here. ORBIT excludes itself automatically."
                            : "No windows match “\(query)”."
                    )
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 244), spacing: 14)], spacing: 14) {
                            ForEach(matchingWindows) { win in
                                WindowPreviewTile(
                                    window: win,
                                    thumbnail: model.windowThumbnails[win.id]
                                ) {
                                    model.activateWindow(win.descriptor)
                                }
                                .contextMenu {
                                    Button("Switch to Window") { model.activateWindow(win.descriptor) }
                                    if model.permissions.accessibility.isGranted {
                                        Button("Close Window", role: .destructive) {
                                            _ = WindowDiscoveryService.close(window: win.descriptor)
                                            model.refreshWindows()
                                        }
                                    }
                                    if let bid = win.descriptor.bundleIdentifier {
                                        Divider()
                                        Button("Exclude \(win.descriptor.appName)") {
                                            var updated = model.switcherConfig
                                            updated.toggleExclusion(bundleIdentifier: bid)
                                            model.updateSwitcherConfig(updated)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .padding(OrbitTheme.Spacing.page)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            model.refreshPermissions()
            model.refreshWindows()
        }
        .alert(
            "Couldn’t switch",
            isPresented: Binding(get: { model.lastError != nil }, set: { if !$0 { model.lastError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.lastError ?? "")
        }
    }

    private var triggerGlyph: String {
        switch model.switcherConfig.hotkeyPreset.triggerModifier {
        case .control: "⌃"
        case .command: "⌘"
        default: "⌥"
        }
    }

    private var cycleKeyLabel: String {
        model.switcherConfig.hotkeyPreset.keyCode == 48 ? "Tab / ⇧Tab" : "Space"
    }

    @ViewBuilder
    private var hotkeyBadge: some View {
        switch model.hotkeyStatus {
        case .active(let preset):
            OrbitPill(title: preset.displayName, tint: OrbitColors.accent(scheme), systemImage: "keyboard")
        case .conflict(let preset, _):
            OrbitPill(title: "\(preset.displayName) conflict", tint: OrbitColors.warning(scheme), systemImage: "exclamationmark.triangle")
        case .disabled:
            OrbitPill(title: "Hotkey off", tint: OrbitColors.secondaryInk(scheme))
        }
    }

    @ViewBuilder
    private var commandTabBadge: some View {
        switch model.commandTabStatus {
        case .active:
            OrbitPill(title: "⌘Tab Active", tint: OrbitColors.accent(scheme), systemImage: "checkmark.circle.fill")
        case .requiresAccessibility:
            OrbitPill(title: "⌘Tab needs Accessibility", tint: OrbitColors.warning(scheme), systemImage: "lock.shield")
        case .failed:
            OrbitPill(title: "⌘Tab unavailable", tint: OrbitColors.danger(scheme))
        case .disabled:
            OrbitPill(title: "System ⌘Tab unchanged", tint: OrbitColors.secondaryInk(scheme))
        }
    }
}

private struct ApplicationTile: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false
    let app: SwitchableApplication
    let thumbnail: NSImage?
    let windowCount: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(OrbitColors.subtleWell(scheme))
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .overlay {
                        if let thumbnail {
                            Image(nsImage: thumbnail)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else if let icon = app.icon {
                            Image(nsImage: icon)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 48, height: 48)
                        } else {
                            Image(systemName: "app.dashed")
                                .font(.system(size: 30, weight: .light))
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if thumbnail != nil, let icon = app.icon {
                            Image(nsImage: icon)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 28, height: 28)
                                .shadow(color: .black.opacity(0.30), radius: 5, y: 2)
                                .padding(8)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(OrbitColors.hairline(scheme), lineWidth: 0.75)
                    }

                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(app.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                            .lineLimit(1)
                        Text(windowCount > 0 ? OrbitFormat.count(windowCount, singular: "window") : (app.isHidden ? "Hidden" : "Running"))
                            .font(.system(size: 11))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if isHovering {
                        OrbitPill(title: "Switch", tint: OrbitColors.controlAccent)
                    } else if app.isHidden {
                        OrbitPill(title: "Hidden", tint: OrbitColors.tertiaryInk(scheme))
                    }
                }
            }
            .padding(10)
            .background(
                OrbitColors.groupedSurface(scheme),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isHovering ? OrbitColors.controlAccent.opacity(0.65) : OrbitColors.hairline(scheme), lineWidth: isHovering ? 1.25 : 1)
            }
            .shadow(color: isHovering ? .black.opacity(scheme == .dark ? 0.28 : 0.08) : .clear, radius: 10, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(TilePressStyle(reduceMotion: reduceMotion))
        .onHover { isHovering = $0 }
    }
}

private struct WindowPreviewTile: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false
    let window: DiscoveredWindow
    let thumbnail: NSImage?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(OrbitColors.subtleWell(scheme))
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .overlay {
                        if let thumbnail {
                            Image(nsImage: thumbnail)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else if let icon = window.appIcon {
                            Image(nsImage: icon)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 48, height: 48)
                        } else {
                            Image(systemName: "macwindow")
                                .font(.system(size: 30, weight: .light))
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if thumbnail != nil, let icon = window.appIcon {
                            Image(nsImage: icon)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 26, height: 26)
                                .shadow(color: .black.opacity(0.32), radius: 5, y: 2)
                                .padding(8)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(OrbitColors.hairline(scheme), lineWidth: 0.75)
                    }

                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(window.descriptor.displayTitle)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(window.descriptor.appName)
                            .font(.system(size: 11))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if isHovering {
                        OrbitPill(title: "Switch", tint: OrbitColors.controlAccent)
                    } else if !window.descriptor.isOnScreen {
                        OrbitPill(title: "Space", tint: OrbitColors.tertiaryInk(scheme))
                    }
                }
            }
            .padding(10)
            .background(
                OrbitColors.groupedSurface(scheme),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isHovering ? OrbitColors.controlAccent.opacity(0.65) : OrbitColors.hairline(scheme), lineWidth: isHovering ? 1.25 : 1)
            }
            .shadow(color: isHovering ? .black.opacity(scheme == .dark ? 0.28 : 0.08) : .clear, radius: 10, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(TilePressStyle(reduceMotion: reduceMotion))
        .onHover { isHovering = $0 }
    }
}

private struct TilePressStyle: ButtonStyle {
    let reduceMotion: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect((configuration.isPressed && !reduceMotion) ? 0.985 : 1.0)
            .animation(reduceMotion ? nil : OrbitTheme.Motion.quick, value: configuration.isPressed)
    }
}

private struct PermissionCards: View {
    @Environment(\.colorScheme) private var scheme
    let snapshot: OrbitPermissionSnapshot
    let onRecheck: () -> Void

    var body: some View {
        OrbitGroupedSection {
            OrbitSettingsRow(
                title: "Permissions unlock live previews & exact titles",
                subtitle: "Screen Recording: \(snapshot.screenRecording.displayName) · Accessibility: \(snapshot.accessibility.displayName)",
                symbol: "lock.shield",
                symbolTint: OrbitColors.warning(scheme)
            ) {
                HStack(spacing: 8) {
                    if !snapshot.screenRecording.isGranted {
                        Button("Screen Recording…") {
                            PermissionCheckService.requestScreenRecording()
                        }
                        .buttonStyle(OrbitSecondaryButtonStyle())
                    }
                    if !snapshot.accessibility.isGranted {
                        Button("Accessibility…") {
                            PermissionCheckService.requestAccessibility()
                        }
                        .buttonStyle(OrbitSecondaryButtonStyle())
                    }
                    Button("Re-check", action: onRecheck)
                        .buttonStyle(OrbitGhostButtonStyle())
                }
            }
        }
    }
}
