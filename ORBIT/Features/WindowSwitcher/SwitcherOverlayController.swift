import AppKit
import SwiftUI
import ApplicationServices
import CoreGraphics
import OrbitCore

private final class SwitcherPanel: NSPanel {
    var onCancelRequested: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancelRequested?()
    }
}

/// Manages the native floating glass Window Switcher HUD across Spaces & monitors.
/// - Hold modifier (`⌥`/`⌃`/`⌘`) + tap `Tab` / `⇧Tab` to cycle; ALWAYS hides and switches immediately on release.
/// - Zero `TextField` exists in the responder chain while browsing so AppKit can never auto-pin the overlay.
/// - 40ms hardware `CGEventSource` modifier watchdog backs up local+global `flagsChanged` monitors for
///   rock-solid release-to-hide even when Orbit's main window is closed or over full-screen Spaces.
/// - Maintains a warm rolling parallel `ScreenCaptureKit` thumbnail cache for instant frame-0 previews.
@MainActor
final class SwitcherOverlayController: ObservableObject {
    @Published private(set) var isVisible = false
    @Published private(set) var overlayPresented = false
    @Published private(set) var isExiting = false
    @Published private(set) var isSearching = false
    @Published private(set) var activeMode: SwitcherMode = .applications
    @Published private(set) var query = ""
    @Published private(set) var selectedIndex = 0
    @Published private(set) var filteredApps: [SwitchableApplication] = []
    @Published private(set) var filteredWindows: [DiscoveredWindow] = []
    @Published private(set) var thumbnails: [UInt32: NSImage] = [:]
    @Published private(set) var axTrusted = false
    @Published private(set) var screenRecordingGranted = false
    @Published private(set) var config: WindowSwitcherConfiguration = .default
    @Published private(set) var focusSearchToken = 0
    @Published private(set) var keyboardSelectionToken = 0

    var itemCount: Int {
        activeMode == .applications ? filteredApps.count : filteredWindows.count
    }

    var shouldShowThumbnails: Bool {
        config.showWindowThumbnails && screenRecordingGranted
    }

    private let appService: RunningApplicationService
    private var panel: SwitcherPanel?
    private var keyMonitor: Any?
    private var localFlagsMonitor: Any?
    private var globalFlagsMonitor: Any?
    private var clickOutsideMonitor: Any?
    private var modifierWatchdogTask: Task<Void, Never>?
    private var thumbnailTask: Task<Void, Never>?
    private var dismissTask: Task<Void, Never>?
    private var allApps: [SwitchableApplication] = []
    private var allWindows: [DiscoveredWindow] = []
    private var primaryWindowByPID: [pid_t: SwitchableWindowDescriptor] = [:]
    private var activeTriggerModifier: SwitcherModifierFlags?
    private var isPinnedForSearch = false
    private var forwardCarbonActive = false
    private var backwardCarbonActive = false

    var onDismissed: (() -> Void)?
    var onThumbnailsUpdated: (([UInt32: NSImage]) -> Void)?
    var appResourceStats: ((pid_t) -> (memoryBytes: UInt64, cpuPercent: Double)?)?

    func resourceStats(for pid: pid_t) -> (memoryBytes: UInt64, cpuPercent: Double)? {
        appResourceStats?(pid)
    }

    init(appService: RunningApplicationService) {
        self.appService = appService
    }

    func updateConfig(_ newConfig: WindowSwitcherConfiguration) {
        config = newConfig
    }

    func updateCarbonHotkeyState(forwardActive: Bool, backwardActive: Bool) {
        forwardCarbonActive = forwardActive
        backwardCarbonActive = backwardActive
    }

    func subtitle(for app: SwitchableApplication) -> String? {
        if let win = primaryWindowByPID[app.id], win.hasDistinctTitle {
            return win.displayTitle
        }
        return app.isHidden ? "Hidden" : nil
    }

    func primaryThumbnail(for app: SwitchableApplication) -> NSImage? {
        guard shouldShowThumbnails else { return nil }
        if let primary = primaryWindowByPID[app.id], let img = thumbnails[primary.id] {
            return img
        }
        for win in allWindows where win.descriptor.pid == app.id {
            if let img = thumbnails[win.id] {
                return img
            }
        }
        return nil
    }

    func windowCount(for app: SwitchableApplication) -> Int {
        allWindows.reduce(0) { $0 + ($1.descriptor.pid == app.id ? 1 : 0) }
    }

    /// Explicitly enters search mode (`⌥ + S` or clicking search capsule), pinning the overlay
    /// open and activating the panel so typing works even when Orbit's main window is closed.
    func beginSearch() {
        isSearching = true
        isPinnedForSearch = true
        activeTriggerModifier = nil
        modifierWatchdogTask?.cancel()
        modifierWatchdogTask = nil
        focusSearchToken += 1
        panel?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func warmThumbnailsInBackground(windowIDs: [UInt32]? = nil) {
        screenRecordingGranted = CGPreflightScreenCaptureAccess()
        guard config.showWindowThumbnails, screenRecordingGranted else {
            return
        }
        let ids: [UInt32]
        if let windowIDs {
            ids = windowIDs
        } else {
            let discovered = WindowDiscoveryService.discoverWindows(
                mruRankProvider: { [appService] pid in appService.mruRank(for: pid) },
                config: config,
                query: ""
            )
            allWindows = discovered
            rebuildPrimaryWindowMap()
            ids = discovered.map(\.id)
        }
        captureAndMergeThumbnails(windowIDs: ids, maxW: 520, maxH: 325)
    }

    func show(
        mode: SwitcherMode? = nil,
        advanceInitialSelection: Bool = false,
        backwards: Bool = false,
        triggerModifier: SwitcherModifierFlags? = nil,
        pinOpen: Bool = false
    ) {
        dismissTask?.cancel()
        dismissTask = nil
        modifierWatchdogTask?.cancel()
        modifierWatchdogTask = nil
        isExiting = false
        overlayPresented = false
        isSearching = false
        isPinnedForSearch = pinOpen
        activeTriggerModifier = pinOpen ? nil : triggerModifier

        axTrusted = AXIsProcessTrusted()
        screenRecordingGranted = CGPreflightScreenCaptureAccess()
        activeMode = mode ?? config.defaultMode
        query = ""

        reloadItems()
        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let firstMatchesFrontmost = (activeMode == .applications && filteredApps.first?.id == frontmostPID)
            || (activeMode == .windows && filteredWindows.first?.descriptor.pid == frontmostPID)

        if advanceInitialSelection || backwards {
            selectedIndex = SwitcherSessionLogic.initialSelectionIndex(
                itemCount: itemCount,
                firstMatchesFrontmost: firstMatchesFrontmost,
                backwards: backwards
            )
        } else {
            selectedIndex = 0
        }

        // If opened via a modifier hotkey (quick tap of ⌥+Tab) and that modifier is already physically
        // released before this callback ran, commit straight to the target app like native ⌘+Tab.
        if !pinOpen, let triggerModifier, !triggerModifier.isEmpty {
            let liveFlags = Self.currentModifierFlags()
            if !liveFlags.contains(triggerModifier), itemCount > 0 {
                commitSelection()
                return
            }
        }

        if panel == nil {
            createPanel()
        }
        positionPanel()
        panel?.orderFrontRegardless()
        panel?.makeKey()
        panel?.makeFirstResponder(nil)
        isVisible = true
        installMonitors()

        if !pinOpen, let triggerModifier, !triggerModifier.isEmpty {
            startModifierWatchdog(triggerModifier: triggerModifier)
        }

        // Kick off parallel refresh of thumbnails while cached frames already render on frame 0!
        if shouldShowThumbnails {
            let maxW = max(360, Int(config.thumbnailSize.cardWidth * 2))
            let maxH = max(225, Int(config.thumbnailSize.previewHeight * 2))
            captureAndMergeThumbnails(windowIDs: allWindows.map(\.id), maxW: maxW, maxH: maxH)
        }

        // Materialize HUD smoothly on the next frame commit.
        Task { @MainActor [weak self] in
            await Task.yield()
            guard let self, self.isVisible else { return }
            self.overlayPresented = true
        }
    }

    /// Handles forward/backward hotkey cycling:
    /// - When closed: opens overlay and arms hold-to-cycle / release-to-hide on `triggerModifier`.
    /// - When open: ALWAYS cycles selection (never toggles closed).
    func cycleFromHotkey(backwards: Bool, triggerModifier: SwitcherModifierFlags? = nil) {
        if !isVisible {
            show(
                mode: config.defaultMode,
                advanceInitialSelection: true,
                backwards: backwards,
                triggerModifier: triggerModifier,
                pinOpen: false
            )
            return
        }
        if let triggerModifier, !triggerModifier.isEmpty, !isPinnedForSearch {
            activeTriggerModifier = triggerModifier
            startModifierWatchdog(triggerModifier: triggerModifier)
        }
        step(delta: backwards ? -1 : 1)
    }

    func handleExternalModifierRelease(_ modifier: SwitcherModifierFlags) {
        guard isVisible else { return }
        if SwitcherSessionLogic.shouldCommitOnModifierChange(
            activeTrigger: activeTriggerModifier,
            currentModifiers: Self.currentModifierFlags().subtracting(modifier),
            isPinnedForSearch: isPinnedForSearch
        ) {
            commitSelection()
        }
    }

    func switchMode(to mode: SwitcherMode) {
        guard activeMode != mode else { return }
        activeMode = mode
        selectedIndex = 0
        applyFilter()
        positionPanel()
        if shouldShowThumbnails {
            captureAndMergeThumbnails(windowIDs: allWindows.map(\.id), maxW: 520, maxH: 325)
        }
    }

    func updateQuery(_ newQuery: String) {
        if !newQuery.isEmpty {
            isPinnedForSearch = true
            activeTriggerModifier = nil
            modifierWatchdogTask?.cancel()
            modifierWatchdogTask = nil
        }
        query = newQuery
        selectedIndex = 0
        applyFilter()
        positionPanel()
    }

    func step(delta: Int) {
        selectedIndex = SwitcherLogic.stepIndex(current: selectedIndex, delta: delta, count: itemCount)
        keyboardSelectionToken &+= 1
    }

    /// Moves selection to the card under the mouse cursor without scrolling the strip away from the pointer.
    func selectIndexFromHover(_ index: Int) {
        guard isVisible, index >= 0, index < itemCount, selectedIndex != index else { return }
        selectedIndex = index
    }

    func selectAndCommit(index: Int) {
        guard index >= 0 && index < itemCount else { return }
        selectedIndex = index
        commitSelection()
    }

    /// Activates the target app/window IMMEDIATELY on the same frame and fades out the HUD.
    func commitSelection() {
        let count = itemCount
        guard count > 0 else {
            dismiss()
            return
        }
        let idx = min(max(selectedIndex, 0), count - 1)
        if activeMode == .applications {
            let target = filteredApps[idx]
            dismiss()
            _ = appService.activate(target)
        } else {
            let target = filteredWindows[idx].descriptor
            dismiss()
            _ = WindowDiscoveryService.activate(window: target)
        }
    }

    func closeOrQuitSelected() {
        guard itemCount > 0 else { return }
        let idx = min(max(selectedIndex, 0), itemCount - 1)
        if activeMode == .applications {
            let target = filteredApps[idx]
            if target.id == getpid() {
                dismiss()
                NSApp.terminate(nil)
                return
            }
            _ = appService.quit(target)
            allApps.removeAll { $0.id == target.id }
            applyFilter()
        } else {
            let target = filteredWindows[idx].descriptor
            if WindowDiscoveryService.close(window: target) {
                allWindows.removeAll { $0.id == target.id }
                applyFilter()
            }
        }
        positionPanel()
    }

    func dismiss() {
        modifierWatchdogTask?.cancel()
        modifierWatchdogTask = nil
        activeTriggerModifier = nil
        isPinnedForSearch = false
        isSearching = false
        removeMonitors()
        isVisible = false
        onDismissed?()

        guard let currentPanel = panel else {
            overlayPresented = false
            return
        }

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduceMotion {
            isExiting = false
            overlayPresented = false
            currentPanel.orderOut(nil)
            return
        }

        isExiting = true
        dismissTask?.cancel()
        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled, let self, !self.isVisible else { return }
            self.panel?.orderOut(nil)
            self.isExiting = false
            self.overlayPresented = false
        }
    }

    // MARK: - Data & thumbnail cache

    private func reloadItems() {
        let excluded = Set(config.excludedBundleIdentifiers)
        allApps = appService.runningApplications(sortOrder: config.sortOrder, excludedBundleIDs: excluded)
        allWindows = WindowDiscoveryService.discoverWindows(
            mruRankProvider: { [appService] pid in appService.mruRank(for: pid) },
            config: config,
            query: ""
        )
        rebuildPrimaryWindowMap()
        // Prune stale closed window thumbnails while keeping live cached images instant!
        let liveIDs = Set(allWindows.map(\.id))
        thumbnails = thumbnails.filter { liveIDs.contains($0.key) }
        applyFilter()
    }

    private func rebuildPrimaryWindowMap() {
        var map: [pid_t: SwitchableWindowDescriptor] = [:]
        // Prefer on-screen windows with distinct titles first.
        for win in allWindows {
            let pid = win.descriptor.pid
            if let existing = map[pid] {
                if !existing.isOnScreen && win.descriptor.isOnScreen {
                    map[pid] = win.descriptor
                } else if existing.isOnScreen == win.descriptor.isOnScreen && !existing.hasDistinctTitle && win.descriptor.hasDistinctTitle {
                    map[pid] = win.descriptor
                }
            } else {
                map[pid] = win.descriptor
            }
        }
        primaryWindowByPID = map
    }

    private func captureAndMergeThumbnails(windowIDs: [UInt32], maxW: Int, maxH: Int) {
        guard !windowIDs.isEmpty, CGPreflightScreenCaptureAccess() else { return }
        thumbnailTask?.cancel()
        thumbnailTask = Task { [weak self] in
            let captured = await WindowDiscoveryService.captureThumbnails(windowIDs: windowIDs, maxWidth: maxW, maxHeight: maxH)
            guard !Task.isCancelled, let self else { return }
            let liveSet = Set(windowIDs)
            var merged = self.thumbnails.filter { liveSet.contains($0.key) }
            for (id, image) in captured {
                merged[id] = image
            }
            self.thumbnails = merged
            self.onThumbnailsUpdated?(merged)
        }
    }

    private func applyFilter() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        filteredApps = allApps.filter { app in
            if trimmed.isEmpty { return true }
            let winTitle = primaryWindowByPID[app.id]?.displayTitle ?? ""
            return app.name.localizedCaseInsensitiveContains(trimmed)
                || winTitle.localizedCaseInsensitiveContains(trimmed)
                || (app.bundleIdentifier?.localizedCaseInsensitiveContains(trimmed) ?? false)
        }

        let excluded = Set(config.excludedBundleIdentifiers)
        let sortedDescriptors = SwitcherLogic.filterAndSortWindows(
            allWindows.map(\.descriptor),
            query: query,
            sortOrder: config.sortOrder,
            excludedBundleIDs: excluded
        )
        let byID = Dictionary(uniqueKeysWithValues: allWindows.map { ($0.id, $0) })
        filteredWindows = sortedDescriptors.compactMap { desc in
            guard let original = byID[desc.id] else { return nil }
            return DiscoveredWindow(descriptor: desc, appIcon: original.appIcon)
        }

        if selectedIndex >= itemCount {
            selectedIndex = max(0, itemCount - 1)
        }
    }

    // MARK: - Hardware modifier watchdog (0% idle CPU; runs ONLY while overlay is open)

    private func startModifierWatchdog(triggerModifier: SwitcherModifierFlags) {
        modifierWatchdogTask?.cancel()
        modifierWatchdogTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(35))
                guard !Task.isCancelled, let self, self.isVisible, !self.isPinnedForSearch else { break }
                let liveFlags = Self.currentModifierFlags()
                if SwitcherSessionLogic.shouldCommitOnModifierChange(
                    activeTrigger: triggerModifier,
                    currentModifiers: liveFlags,
                    isPinnedForSearch: self.isPinnedForSearch
                ) {
                    self.commitSelection()
                    break
                }
            }
        }
    }

    // MARK: - Frameless transparent NSPanel & positioning

    private func createPanel() {
        let hosting = NSHostingView(rootView: SwitcherOverlayView(controller: self))
        let newPanel = SwitcherPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 480),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newPanel.onCancelRequested = { [weak self] in
            guard let self else { return }
            if !self.query.isEmpty {
                self.updateQuery("")
            } else {
                self.dismiss()
            }
        }
        newPanel.level = .popUpMenu
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = false
        newPanel.hidesOnDeactivate = false
        newPanel.isReleasedWhenClosed = false
        newPanel.contentView = hosting
        panel = newPanel
    }

    private func positionPanel() {
        guard let panel else { return }
        let targetScreen = resolveTargetScreen() ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let desiredWidth: CGFloat
        let desiredHeight: CGFloat

        switch config.layout {
        case .compactList:
            desiredWidth = max(440, config.listWidth.points + 60) + 56
            let visibleCards = max(1, min(itemCount, 6))
            desiredHeight = CGFloat(visibleCards) * 66 + 116
        case .horizontalStrip:
            let cardW: CGFloat = 180
            let spacing: CGFloat = 10
            let count = max(1, min(itemCount, 5))
            let viewportW = CGFloat(count) * cardW + CGFloat(max(0, count - 1)) * spacing + 4
            desiredWidth = min(visibleFrame.width - 48, viewportW + 48)
            desiredHeight = 290
        case .grid:
            let cardW: CGFloat = 180
            let spacing: CGFloat = 10
            let cols = max(1, min(itemCount, 5))
            let rows = max(1, Int(ceil(Double(itemCount) / Double(cols))))
            let viewportW = CGFloat(cols) * cardW + CGFloat(max(0, cols - 1)) * spacing + 4
            desiredWidth = min(visibleFrame.width - 48, viewportW + 48)
            desiredHeight = min(visibleFrame.height - 96, CGFloat(rows) * 190 + 100)
        }

        let originX = visibleFrame.midX - desiredWidth / 2
        let originY = visibleFrame.midY - desiredHeight / 2 + 12
        panel.setFrame(NSRect(x: originX, y: originY, width: desiredWidth, height: desiredHeight), display: true)
    }

    private func resolveTargetScreen() -> NSScreen? {
        switch config.monitorPlacement {
        case .pointerDisplay:
            let mouse = NSEvent.mouseLocation
            return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
        case .mainDisplay:
            return NSScreen.screens.first
        case .focusedDisplay:
            if let activePID = NSWorkspace.shared.frontmostApplication?.processIdentifier,
               let firstWin = allWindows.first(where: { $0.descriptor.pid == activePID }) {
                let pt = NSPoint(x: firstWin.descriptor.bounds.midX, y: firstWin.descriptor.bounds.midY)
                if let match = NSScreen.screens.first(where: { NSMouseInRect(pt, $0.frame, false) }) {
                    return match
                }
            }
            return NSScreen.main
        }
    }

    // MARK: - Keyboard, modifier-release & outside-click monitors

    private func installMonitors() {
        removeMonitors()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            let mods = event.modifierFlags.intersection([.command, .option, .control])
            let switcherMods = Self.convertFlags(event.modifierFlags)

            // Carbon owns the global chord so ⌥+Tab / ⌥+⇧+Tab never double-step.
            if SwitcherSessionLogic.shouldIgnoreDuplicateLocalEvent(
                carbonActive: self.forwardCarbonActive,
                backwardCarbonActive: self.backwardCarbonActive,
                preset: self.config.hotkeyPreset,
                eventKeyCode: UInt32(event.keyCode),
                eventModifiers: switcherMods
            ) {
                return nil
            }

            switch event.keyCode {
            case 53: // Escape
                if !self.query.isEmpty {
                    self.updateQuery("")
                } else {
                    self.dismiss()
                }
                return nil
            case 36, 76: // Return / Enter
                self.commitSelection()
                return nil
            case 48: // Tab (bare Tab / Shift+Tab, or when Carbon isn't owning Tab)
                self.step(delta: event.modifierFlags.contains(.shift) ? -1 : 1)
                return nil
            case 123, 126: // Left / Up
                self.step(delta: -1)
                return nil
            case 124, 125: // Right / Down
                self.step(delta: 1)
                return nil
            default:
                if mods == .option {
                    // Use hardware keyCodes because Option modifies `charactersIgnoringModifiers` (e.g. ⌥Q -> "œ").
                    if event.keyCode == 1 { // ⌥S
                        self.beginSearch()
                        return nil
                    }
                    if event.keyCode == 12 { // ⌥Q
                        self.closeOrQuitSelected()
                        return nil
                    }
                }
                if mods == .command, let chars = event.charactersIgnoringModifiers?.lowercased() {
                    if chars == "m" {
                        self.switchMode(to: self.activeMode == .applications ? .windows : .applications)
                        return nil
                    }
                    if chars == "q" || chars == "w" {
                        self.closeOrQuitSelected()
                        return nil
                    }
                    if let digit = Int(chars), (1...9).contains(digit), digit <= self.itemCount {
                        self.selectAndCommit(index: digit - 1)
                        return nil
                    }
                }
                return event
            }
        }

        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard let self, self.isVisible else { return event }
            self.handleModifierFlagsChanged(Self.convertFlags(event.modifierFlags))
            return event
        }

        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let flags = Self.convertFlags(event.modifierFlags)
            Task { @MainActor [weak self] in
                guard let self, self.isVisible else { return }
                self.handleModifierFlagsChanged(flags)
            }
        }

        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isVisible else { return }
                self.dismiss()
            }
        }
    }

    private func handleModifierFlagsChanged(_ flags: SwitcherModifierFlags) {
        if SwitcherSessionLogic.shouldCommitOnModifierChange(
            activeTrigger: activeTriggerModifier,
            currentModifiers: flags,
            isPinnedForSearch: isPinnedForSearch
        ) {
            commitSelection()
        }
    }

    private func removeMonitors() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if let localFlags = localFlagsMonitor {
            NSEvent.removeMonitor(localFlags)
            localFlagsMonitor = nil
        }
        if let globalFlags = globalFlagsMonitor {
            NSEvent.removeMonitor(globalFlags)
            globalFlagsMonitor = nil
        }
        if let outside = clickOutsideMonitor {
            NSEvent.removeMonitor(outside)
            clickOutsideMonitor = nil
        }
    }

    private static func convertFlags(_ flags: NSEvent.ModifierFlags) -> SwitcherModifierFlags {
        var result: SwitcherModifierFlags = []
        if flags.contains(.shift) { result.insert(.shift) }
        if flags.contains(.control) { result.insert(.control) }
        if flags.contains(.option) { result.insert(.option) }
        if flags.contains(.command) { result.insert(.command) }
        return result
    }

    private static func currentModifierFlags() -> SwitcherModifierFlags {
        let cg = CGEventSource.flagsState(.combinedSessionState)
        var result: SwitcherModifierFlags = []
        if cg.contains(.maskShift) { result.insert(.shift) }
        if cg.contains(.maskControl) { result.insert(.control) }
        if cg.contains(.maskAlternate) { result.insert(.option) }
        if cg.contains(.maskCommand) { result.insert(.command) }
        return result
    }
}
