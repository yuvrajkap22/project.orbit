import Foundation
import Combine
import SwiftUI
import AppKit
import OrbitCore

private final class WorkspaceNotificationToken: @unchecked Sendable {
    private let token: any NSObjectProtocol
    private let center: NotificationCenter

    init(token: any NSObjectProtocol, center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.token = token
        self.center = center
    }

    deinit {
        center.removeObserver(token)
    }
}

@MainActor
final class OrbitAppModel: ObservableObject {
    @Published private(set) var snapshot = SystemSnapshot.empty
    @Published private(set) var history = MetricHistoryBuffer(capacity: 36)
    @Published private(set) var storedHistory: [HistorySample] = []
    @Published private(set) var storedSampleCount: Int = 0
    @Published private(set) var processes: [ProcessRecord] = []
    @Published private(set) var applications: [SwitchableApplication] = []
    @Published private(set) var discoveredWindows: [DiscoveredWindow] = []
    @Published private(set) var windowThumbnails: [UInt32: NSImage] = [:]
    @Published private(set) var permissions = OrbitPermissionSnapshot.unknown
    @Published private(set) var isMonitoringPaused = false
    @Published private(set) var isScanningDisk = false
    @Published private(set) var diskScanProgress: DiskScanProgress?
    @Published private(set) var diskScanResult: DiskScanResult?
    @Published private(set) var hotkeyStatus: GlobalHotkeyStatus = .disabled
    @Published private(set) var commandTabStatus: CommandTabTapStatus = .disabled
    @Published var switcherConfig: WindowSwitcherConfiguration = .default
    @Published var windowMgmtConfig: WindowManagementConfiguration = .default
    @Published var selectedSection: NavigationSection = .overview
    @Published var isMainWindowVisible = false
    @Published var isMenuBarPopoverVisible = false
    @Published var selectedMenuBarTab: MenuBarPopoverTab = .cpu
    @Published var switcherMode: SwitcherMode = .applications
    @Published var selectedHistoryRange: HistoryRange = .fiveMinutes
    @Published var historyRetention: HistoryRetentionPolicy = .oneDay
    @Published var menuBarConfig: MenuBarConfiguration = .default
    @Published var lastError: String?
    @Published private(set) var licenseStatusMessage: String?

    let hostInfo: OrbitHostInfo
    let entitlements: FeatureRegistry
    let licenseVerifier: any LicenseVerifying
    let keepAwake = KeepAwakeController()
    let batteryAlerts = BatteryAlertService()
    lazy var clipboard = ClipboardMonitorService(preferences: preferences)
    let hotkeyService = GlobalHotkeyService()
    lazy var updateService = OrbitUpdateService(currentVersion: hostInfo.appVersion, preferences: preferences)
    let updateToast = UpdateToastController()
    lazy var switcherOverlay = SwitcherOverlayController(appService: applicationService)
    private let preferences: any OrbitPreferencesStore
    private let collector = SystemMetricsCollector()
    private let processMonitor = ProcessMonitorService()
    private let applicationService = RunningApplicationService()
    private let historyStore: MetricsHistoryStore
    private var refreshTask: Task<Void, Never>?
    private var loopTask: Task<Void, Never>?
    private var diskScanTask: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []
    private var wakeObserver: WorkspaceNotificationToken?
    private var activeObserver: WorkspaceNotificationToken?
    private var samplingInterval: TimeInterval
    private var tickCounter = 0

    init(
        preferences: any OrbitPreferencesStore = UserDefaultsPreferencesStore(),
        entitlements: FeatureRegistry = FeatureRegistry(),
        licenseVerifier: any LicenseVerifying = LocalOnlyLicenseVerifier(),
        hostInfo: OrbitHostInfo = .current(),
        historyStore: MetricsHistoryStore? = nil
    ) {
        self.preferences = preferences
        self.entitlements = entitlements
        self.licenseVerifier = licenseVerifier
        self.hostInfo = hostInfo

        let storedInterval = preferences.double(forKey: OrbitPreferenceKey.monitoringInterval) ?? 2.0
        self.samplingInterval = [1.0, 2.0, 5.0].contains(storedInterval) ? storedInterval : 2.0

        let retention = HistoryRetentionPolicy.from(storedValue: preferences.string(forKey: OrbitPreferenceKey.historyRetention))
        self.historyRetention = retention

        self.historyStore = historyStore ?? MetricsHistoryStore(
            databaseURL: MetricsHistoryStore.defaultDatabaseURL(),
            retentionPolicy: retention
        )

        if let storedRange = preferences.string(forKey: OrbitPreferenceKey.historyRange),
           let range = HistoryRange(rawValue: storedRange) {
            self.selectedHistoryRange = range
        }

        if let encodedBar = preferences.string(forKey: OrbitPreferenceKey.menuBarConfiguration) {
            self.menuBarConfig = MenuBarConfiguration.decoded(from: encodedBar)
        }

        if let storedMode = preferences.string(forKey: OrbitPreferenceKey.defaultSwitcherMode),
           let mode = SwitcherMode(rawValue: storedMode) {
            self.switcherMode = mode
        }

        if let encodedSwitcher = preferences.string(forKey: OrbitPreferenceKey.windowSwitcherConfiguration) {
            self.switcherConfig = WindowSwitcherConfiguration.decoded(from: encodedSwitcher)
        } else {
            self.switcherConfig.defaultMode = self.switcherMode
        }

        if let encodedMgmt = preferences.string(forKey: OrbitPreferenceKey.windowManagementConfiguration) {
            self.windowMgmtConfig = WindowManagementConfiguration.decoded(from: encodedMgmt)
        }

        self.permissions = PermissionCheckService.currentSnapshot()
        self.batteryAlerts.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        configureSwitcherServices()
        configureUpdateService()
        _ = self.clipboard
        observeSleepWake()
        observeAppActivation()
        hydrateHistory()
        startSamplingLoop(warmUpImmediately: true)
    }

    deinit {
        loopTask?.cancel()
        refreshTask?.cancel()
        diskScanTask?.cancel()
    }

    func prepareForTermination() {
        loopTask?.cancel()
        refreshTask?.cancel()
        diskScanTask?.cancel()
        hotkeyService.tearDown()
        switcherOverlay.dismiss()
        updateToast.dismiss()
        clipboard.tearDown()
        keepAwake.releaseAssertion()
    }

    func checkForUpdates() {
        Task { [weak self] in
            await self?.updateService.checkForUpdates(userInitiated: true)
        }
    }

    func showReleaseNotes() {
        let notes = OrbitReleaseHistory.current(version: hostInfo.appVersion)
        updateToast.showReleaseNotes(notes: notes)
    }

    func previewUpdateToast() {
        updateService.previewPostUpdateNotice()
    }

    func isFeatureAvailable(_ feature: OrbitFeature) -> Bool {
        entitlements.isAvailable(feature)
    }

    func verifyLicense() {
        Task { [weak self] in
            guard let self else { return }
            let result = await self.licenseVerifier.verifyStoredLicense()
            self.applyLicenseResult(result, action: "Verification")
        }
    }

    func restorePurchases() {
        Task { [weak self] in
            guard let self else { return }
            let result = await self.licenseVerifier.restorePurchases()
            self.applyLicenseResult(result, action: "Restore")
        }
    }

    private func applyLicenseResult(_ result: LicenseVerificationResult, action: String) {
        switch result {
        case .verified(let state):
            licenseStatusMessage = "\(action) complete — active tier: \(state.effectiveTier.rawValue.capitalized)."
        case .notConfigured:
            licenseStatusMessage = "Running local Free tier. No external payment or license server is configured yet."
        case .failed(let message):
            licenseStatusMessage = message
        }
    }

    private func configureUpdateService() {
        updateService.onPresentNotice = { [weak self] notice in
            self?.updateToast.present(notice: notice)
        }
        updateService.handleAppLaunch()
    }

    func updateSwitcherConfig(_ config: WindowSwitcherConfiguration) {
        switcherConfig = config
        preferences.set(config.defaultMode.rawValue, forKey: OrbitPreferenceKey.defaultSwitcherMode)
        if let encoded = config.encodedString() {
            preferences.set(encoded, forKey: OrbitPreferenceKey.windowSwitcherConfiguration)
        }
        switcherOverlay.updateConfig(config)
        hotkeyService.configure(with: config)
        hotkeyStatus = hotkeyService.hotkeyStatus
        commandTabStatus = hotkeyService.commandTabStatus
        switcherOverlay.updateCarbonHotkeyState(
            forwardActive: hotkeyService.isForwardCarbonActive,
            backwardActive: hotkeyService.backwardHotkeyActive
        )
        refreshWindows()
    }

    func updateWindowManagementConfig(_ config: WindowManagementConfiguration) {
        windowMgmtConfig = config
        if let encoded = config.encodedString() {
            preferences.set(encoded, forKey: OrbitPreferenceKey.windowManagementConfiguration)
        }
    }

    func snapFrontmostWindow(_ action: WindowSnapAction) {
        guard windowMgmtConfig.enabled else { return }
        if !WindowManagementService.applySnap(action, gap: CGFloat(windowMgmtConfig.windowGapPoints)) {
            lastError = "Grant Accessibility permission in Privacy & Permissions to snap windows."
        }
    }

    func applyWindowLayout(_ layout: WindowLayoutPreset) {
        guard windowMgmtConfig.enabled else { return }
        refreshWindows()
        let count = WindowManagementService.applyLayout(layout, windows: discoveredWindows, gap: CGFloat(windowMgmtConfig.windowGapPoints))
        if count == 0 && !permissions.accessibility.isGranted {
            lastError = "Grant Accessibility permission in Privacy & Permissions to apply window layouts."
        }
    }

    func previewSwitcherOverlay(mode: SwitcherMode? = nil) {
        switcherOverlay.updateConfig(switcherConfig)
        switcherOverlay.show(mode: mode ?? switcherMode, advanceInitialSelection: false, pinOpen: true)
    }

    func refreshWindows() {
        permissions = PermissionCheckService.currentSnapshot()
        let excluded = Set(switcherConfig.excludedBundleIdentifiers)
        applications = applicationService.runningApplications(sortOrder: switcherConfig.sortOrder, excludedBundleIDs: excluded)
        discoveredWindows = WindowDiscoveryService.discoverWindows(
            mruRankProvider: { [applicationService] pid in applicationService.mruRank(for: pid) },
            config: switcherConfig
        )
        if switcherConfig.showWindowThumbnails && permissions.screenRecording.isGranted {
            switcherOverlay.warmThumbnailsInBackground(windowIDs: discoveredWindows.map(\.id))
            windowThumbnails = switcherOverlay.thumbnails
        }
    }

    func activateWindow(_ descriptor: SwitchableWindowDescriptor) {
        guard WindowDiscoveryService.activate(window: descriptor) else {
            lastError = "Orbit could not activate window “\(descriptor.displayTitle)”."
            return
        }
    }

    private var processesByPID: [pid_t: ProcessRecord] = [:]

    private func configureSwitcherServices() {
        switcherOverlay.updateConfig(switcherConfig)
        switcherOverlay.appResourceStats = { [weak self] pid in
            guard let record = self?.processesByPID[pid] else { return nil }
            return (record.memoryBytes, record.cpuPercent)
        }
        switcherOverlay.onDismissed = { [weak self] in
            self?.hotkeyService.endCommandTabSession()
        }
        switcherOverlay.onThumbnailsUpdated = { [weak self] cache in
            self?.windowThumbnails = cache
        }
        hotkeyService.onHotkeyCycle = { [weak self] backwards, triggerModifier in
            self?.switcherOverlay.cycleFromHotkey(backwards: backwards, triggerModifier: triggerModifier)
        }
        hotkeyService.onCommandTabCycle = { [weak self] backwards in
            self?.switcherOverlay.cycleFromHotkey(backwards: backwards, triggerModifier: .command)
        }
        hotkeyService.onCommandReleased = { [weak self] in
            self?.switcherOverlay.handleExternalModifierRelease(.command)
        }
        hotkeyService.onEscapePressed = { [weak self] in
            self?.switcherOverlay.dismiss()
        }
        hotkeyService.configure(with: switcherConfig)
        hotkeyStatus = hotkeyService.hotkeyStatus
        commandTabStatus = hotkeyService.commandTabStatus
        switcherOverlay.updateCarbonHotkeyState(
            forwardActive: hotkeyService.isForwardCarbonActive,
            backwardActive: hotkeyService.backwardHotkeyActive
        )
    }

    func startDiskScan() {
        diskScanTask?.cancel()
        isScanningDisk = true
        diskScanProgress = DiskScanProgress(currentCategory: .applications, scannedItems: 0, skippedRestricted: 0)
        diskScanTask = Task { [weak self] in
            let result = await DiskAnalyzerService.scan { progress in
                self?.diskScanProgress = progress
            }
            guard !Task.isCancelled, let self else { return }
            self.diskScanResult = result
            self.isScanningDisk = false
            self.diskScanProgress = nil
        }
    }

    func cancelDiskScan() {
        diskScanTask?.cancel()
        diskScanTask = nil
        isScanningDisk = false
        diskScanProgress = nil
    }

    func moveDiskItemToTrash(_ item: DiskItemRecord) {
        do {
            try DiskAnalyzerService.moveToTrash(item: item)
            if let existing = diskScanResult {
                let remaining = existing.items.filter { $0.path != item.path }
                let updatedSummaries = existing.categorySummaries.map { summary -> DiskCategorySummary in
                    let catItems = remaining.filter { $0.category == summary.category }
                    let bytes = catItems.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
                    return DiskCategorySummary(category: summary.category, totalBytes: bytes, itemCount: catItems.count)
                }
                diskScanResult = DiskScanResult(
                    volume: DiskAnalyzerService.volumeSnapshot(),
                    categorySummaries: updatedSummaries,
                    items: remaining,
                    skippedRestrictedCount: existing.skippedRestrictedCount
                )
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    private var isSamplingInFlight = false
    private var pendingForcedScan = false
    private var activeRefreshID = UUID()
    private var lastProcessScanDate: Date?

    /// Warms live process deltas when opening the menu-bar popover with the main window closed.
    func warmProcessesForPopover() {
        let stale = lastProcessScanDate.map { Date().timeIntervalSince($0) > 5 } ?? true
        if processes.isEmpty {
            refresh(forceProcessScan: true)
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                self?.refresh(forceProcessScan: true)
            }
        } else if stale {
            refresh(forceProcessScan: true)
        }
    }

    func refresh(forceProcessScan: Bool = false) {
        if isSamplingInFlight {
            // Queue a follow-up scan instead of canceling an in-flight tick (preserves CPU baselines).
            if forceProcessScan {
                pendingForcedScan = true
            }
            return
        }
        tickCounter += 1
        let includeProcesses = forceProcessScan
            || isMenuBarPopoverVisible
            || (isMainWindowVisible && (selectedSection == .systemMonitor || selectedSection == .overview || selectedSection == .battery))
        let appMeta = includeProcesses ? ProcessActionService.runningAppMetadata() : [:]

        let token = UUID()
        activeRefreshID = token
        isSamplingInFlight = true
        refreshTask = Task { [weak self, collector, processMonitor, applicationService, historyStore] in
            defer {
                Task { @MainActor [weak self] in
                    guard let self, self.activeRefreshID == token else { return }
                    self.isSamplingInFlight = false
                    if self.pendingForcedScan {
                        self.pendingForcedScan = false
                        self.refresh(forceProcessScan: true)
                    }
                }
            }
            async let metrics = collector.sample()
            let needApps = forceProcessScan || self?.isMainWindowVisible == true || self?.isMenuBarPopoverVisible == true
            let currentSort = self?.switcherConfig.sortOrder ?? .recentlyUsed
            let currentExcluded = Set(self?.switcherConfig.excludedBundleIdentifiers ?? [])
            let newSnapshot = await metrics
            let newApps: [SwitchableApplication]? = needApps
                ? applicationService.runningApplications(sortOrder: currentSort, excludedBundleIDs: currentExcluded)
                : nil

            var newProcesses: [ProcessRecord]?
            if includeProcesses {
                newProcesses = await processMonitor.sample(runningAppMetadata: appMeta)
            }

            guard !Task.isCancelled, let self else { return }
            self.snapshot = newSnapshot
            self.batteryAlerts.evaluate(battery: newSnapshot.battery)
            self.history.append(snapshot: newSnapshot)
            if let newApps {
                self.applications = newApps
            }
            if let newProcesses {
                self.processes = newProcesses
                var map: [pid_t: ProcessRecord] = [:]
                map.reserveCapacity(newProcesses.count)
                for proc in newProcesses {
                    map[proc.id] = proc
                }
                self.processesByPID = map
                self.lastProcessScanDate = .now
                ProcessActionService.pruneIconCache(keeping: Set(newProcesses.map(\.id)))
            }

            let shouldQueryStored = self.isMainWindowVisible
                && (self.selectedSection == .overview || self.selectedSection == .network)
            if newSnapshot.isWarm {
                let sample = HistorySample(snapshot: newSnapshot)
                await historyStore.append(sample)
                if shouldQueryStored {
                    let queried = await historyStore.query(range: self.selectedHistoryRange, maxPoints: 140)
                    let count = await historyStore.sampleCount()
                    guard !Task.isCancelled else { return }
                    self.storedHistory = queried
                    self.storedSampleCount = count
                }
            }
        }
    }

    func reloadStoredHistory() {
        preferences.set(selectedHistoryRange.rawValue, forKey: OrbitPreferenceKey.historyRange)
        Task { [weak self, historyStore] in
            guard let self else { return }
            let queried = await historyStore.query(range: self.selectedHistoryRange, maxPoints: 140)
            let count = await historyStore.sampleCount()
            self.storedHistory = queried
            self.storedSampleCount = count
        }
    }

    func updateHistoryRetention(_ policy: HistoryRetentionPolicy) {
        guard historyRetention != policy else { return }
        historyRetention = policy
        preferences.set(policy.rawValue, forKey: OrbitPreferenceKey.historyRetention)
        Task { [weak self, historyStore] in
            await historyStore.updateRetention(policy)
            guard let self else { return }
            self.storedHistory = await historyStore.query(range: self.selectedHistoryRange, maxPoints: 140)
            self.storedSampleCount = await historyStore.sampleCount()
        }
    }

    func clearHistory() {
        history.reset()
        storedHistory = []
        storedSampleCount = 0
        Task { [historyStore] in
            await historyStore.clear()
        }
    }

    func updateMenuBarConfig(_ config: MenuBarConfiguration) {
        menuBarConfig = config
        if let encoded = config.encodedString() {
            preferences.set(encoded, forKey: OrbitPreferenceKey.menuBarConfiguration)
        }
    }

    func refreshPermissions() {
        permissions = PermissionCheckService.currentSnapshot()
        hotkeyService.configure(with: switcherConfig)
        hotkeyStatus = hotkeyService.hotkeyStatus
        commandTabStatus = hotkeyService.commandTabStatus
        switcherOverlay.updateCarbonHotkeyState(
            forwardActive: hotkeyService.isForwardCarbonActive,
            backwardActive: hotkeyService.backwardHotkeyActive
        )
        if permissions.screenRecording.isGranted && switcherConfig.showWindowThumbnails {
            switcherOverlay.warmThumbnailsInBackground()
        }
    }

    func setMonitoringPaused(_ paused: Bool) {
        guard isMonitoringPaused != paused else { return }
        isMonitoringPaused = paused
        if paused {
            loopTask?.cancel()
            refreshTask?.cancel()
            OrbitLogger.monitoring.info("Live system monitoring paused by user")
        } else {
            OrbitLogger.monitoring.info("Live system monitoring resumed by user")
            startSamplingLoop(warmUpImmediately: true)
        }
    }

    func updateSamplingInterval(_ seconds: TimeInterval) {
        let clamped = max(1.0, min(seconds, 60.0))
        guard samplingInterval != clamped else { return }
        samplingInterval = clamped
        preferences.set(clamped, forKey: OrbitPreferenceKey.monitoringInterval)
        OrbitLogger.monitoring.info("Updated monitoring sampling interval to \(clamped, privacy: .public)s")
        if !isMonitoringPaused {
            startSamplingLoop(warmUpImmediately: false)
        }
    }

    func activate(_ app: SwitchableApplication) {
        guard applicationService.activate(app) else {
            OrbitLogger.switcher.warning("Failed to activate application \(app.name, privacy: .public) (pid: \(app.id))")
            lastError = "Orbit could not activate \(app.name). The application may have quit."
            return
        }
    }

    func activateProcess(_ record: ProcessRecord) {
        guard ProcessActionService.activate(pid: record.id) else {
            lastError = "Orbit could not bring \(record.name) to the front."
            return
        }
    }

    func terminateProcess(_ record: ProcessRecord, force: Bool) {
        guard !record.isProtected else {
            lastError = "\(record.name) is protected and cannot be terminated by Orbit."
            return
        }
        guard ProcessActionService.terminate(pid: record.id, force: force) else {
            lastError = "Orbit could not terminate \(record.name) (PID \(record.id)). It may require elevated privileges or have already exited."
            return
        }
        OrbitLogger.monitoring.info("Requested \(force ? "force " : "", privacy: .public)termination for PID \(record.id)")
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            self?.refresh(forceProcessScan: true)
        }
    }

    /// Per-widget menu bar entries so each icon/value is its own clickable `NSStatusItem`.
    func menuBarEntry(for widget: MenuBarWidgetKind) -> OrbitMenuBarRenderer.Entry? {
        let decimals = menuBarConfig.showDecimals ? 1 : 0
        switch widget {
        case .cpu:
            let val = snapshot.isWarm ? OrbitFormat.percent(snapshot.cpu.total, decimals: decimals) : "--%"
            let text = menuBarConfig.format == .expanded ? "CPU \(val)" : val
            return OrbitMenuBarRenderer.Entry(symbolName: widget.symbol, valueText: text)
        case .memory:
            let val = OrbitFormat.percent(snapshot.memory.utilization, decimals: decimals)
            let text = menuBarConfig.format == .expanded ? "MEM \(val)" : val
            return OrbitMenuBarRenderer.Entry(symbolName: widget.symbol, valueText: text)
        case .gpu:
            guard let util = snapshot.gpu.utilization else { return nil }
            let val = OrbitFormat.percent(util, decimals: decimals)
            let text = menuBarConfig.format == .expanded ? "GPU \(val)" : val
            return OrbitMenuBarRenderer.Entry(symbolName: widget.symbol, valueText: text)
        case .networkDown:
            let val = OrbitFormat.compactRate(snapshot.network.downloadBytesPerSecond)
            let text = menuBarConfig.format == .expanded ? "\(val)/s" : val
            return OrbitMenuBarRenderer.Entry(symbolName: widget.symbol, valueText: text)
        case .networkUp:
            let val = OrbitFormat.compactRate(snapshot.network.uploadBytesPerSecond)
            let text = menuBarConfig.format == .expanded ? "\(val)/s" : val
            return OrbitMenuBarRenderer.Entry(symbolName: widget.symbol, valueText: text)
        case .battery:
            guard let frac = snapshot.battery.chargeFraction else { return nil }
            let val = OrbitFormat.percent(frac)
            return OrbitMenuBarRenderer.Entry(
                symbolName: snapshot.battery.chargingState == .charging ? "battery.100percent.bolt" : widget.symbol,
                valueText: val
            )
        case .storage:
            guard snapshot.diskVolume.totalBytes > 0 else { return nil }
            let val = OrbitFormat.percent(snapshot.diskVolume.utilization)
            return OrbitMenuBarRenderer.Entry(symbolName: widget.symbol, valueText: val)
        }
    }

    var menuBarEntries: [OrbitMenuBarRenderer.Entry] {
        let widgets = menuBarConfig.activeOrderedWidgets
        guard !widgets.isEmpty else { return [] }
        return widgets.compactMap { menuBarEntry(for: $0) }
    }

    var menuBarDisplayText: String {
        let entries = menuBarEntries
        guard !entries.isEmpty else { return "" }
        return entries.map(\.valueText).joined(separator: "  ")
    }

    // MARK: - Private

    private func hydrateHistory() {
        Task { [weak self, historyStore] in
            guard let self else { return }
            let queried = await historyStore.query(range: self.selectedHistoryRange, maxPoints: 140)
            let count = await historyStore.sampleCount()
            self.storedHistory = queried
            self.storedSampleCount = count
        }
    }

    private func observeSleepWake() {
        let token = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.isMonitoringPaused else { return }
                OrbitLogger.monitoring.info("System woke from sleep; resetting tick & network baselines")
                await self.collector.resetAfterWake()
                self.refresh(forceProcessScan: true)
            }
        }
        wakeObserver = WorkspaceNotificationToken(token: token)
    }

    private func observeAppActivation() {
        let token = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let latest = PermissionCheckService.currentSnapshot()
                if latest != self.permissions {
                    self.refreshPermissions()
                }
            }
        }
        activeObserver = WorkspaceNotificationToken(token: token, center: .default)
    }

    private func startSamplingLoop(warmUpImmediately: Bool) {
        loopTask?.cancel()
        loopTask = Task { [weak self] in
            if warmUpImmediately {
                self?.refresh(forceProcessScan: true)
                // Second baseline tick shortly after launch produces real CPU/process deltas instead of 0%.
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                self?.refresh(forceProcessScan: true)
            }

            while !Task.isCancelled {
                let interval = self?.samplingInterval ?? 2.0
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { return }
                self?.refresh()
            }
        }
    }
}
