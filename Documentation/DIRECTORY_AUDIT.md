# Directory Audit & Master Prompt Mapping

Last verified: 28 December 2026 (Milestone 5 completion).

Every file in the repository is mapped directly to its role in the Master Engineering Specification (§20 Project Structure & §23 Required Documentation).

## Root & Build Configuration

| Path | Master Prompt Role | Status |
|---|---|---|
| `Package.swift` | Native Swift 6 / SwiftPM package (`OrbitCore`, `Orbit`, `OrbitCoreTests`, macOS 14+, zero third-party deps) | Active |
| `.gitignore` | Ignores `.build/`, `.swiftpm/`, `DerivedData/`, `*.xcuserstate`, and read-only `Reference/*.zip`/`*.app` | Active |
| `Scripts/render-icon.swift` | Generates `AppIcon.iconset` from original ORBIT orbital geometry | Active |
| `Scripts/build-app.sh` | Builds verified `arm64`-only release `.build/ORBIT.app` (ad-hoc signed, `lipo` + `codesign --verify`) | Active |

## Required Documentation (§23)

| Path | Role |
|---|---|
| `README.md` | Project overview, current milestone status, build/run commands |
| `ARCHITECTURE.md` | Layer boundaries and API choices |
| `DEVELOPMENT_PLAN.md` | Milestone 1–10 tracker |
| `FEATURE_STATUS.md` | Per-feature implementation status |
| `KNOWN_LIMITATIONS.md` | Honest limitations and API constraints |
| `PERMISSIONS.md` | Progressive permission model & read-only checks |
| `BUILD_AND_RELEASE.md` | Toolchain requirements, local bundle build, release status |
| `PERFORMANCE_REPORT.md` | Performance budget & benchmarking placeholder (measured in M9) |
| `FREEMIUM_FEATURE_MATRIX.md` | Configurable Free/Pro entitlement matrix |
| `Documentation/REFERENCE_INSPECTION.md` | Read-only OneMenu 26.18.0 inspection log |
| `Documentation/DIRECTORY_AUDIT.md` | This file — complete repository-to-spec mapping |

## Reference Material (§3)

| Path | Role |
|---|---|
| `Reference/OneMenu-26.18.0-Reference.zip` | Untouched, git-ignored reference archive (SHA-256 verified) |
| `Reference/README.md` | Read-only policy & checksum record |

## `ORBIT/` Application Sources (§20)

### `ORBIT/App/`
- `OrbitApp.swift` — `@main` entry point, `OrbitAppDelegate`, `OrbitWindowCoordinator` (standalone first-launch onboarding before main window), `MenuBarStatusLabel`, and macOS app menu commands.
- `MenuBarPopoverView.swift` — Native translucent macOS popover (`NSVisualEffectView(.popover, .behindWindow)`), circular CPU/MEM/GPU ring gauges, live `.switch` toggles, top processes disclosure, single prominent CTA, and footer strip.
- `OrbitAppModel.swift` — `@MainActor` state boundary, single actor-backed sampling loop with pause/resume, `MetricHistoryBuffer`, SQLite history store, coalesced refresh, permissions & entitlements.
- `OrbitRootView.swift` — NavigationSplitView shell (9 primary sections), dual-theme override, motion scope, and onboarding replay callback.

### `ORBIT/Core/` (`OrbitCore` library target, links system `libsqlite3`)
- `Configuration/AppConfiguration.swift` — `NavigationSection` (9 sections), `SwitcherMode`, `OrbitAppearanceMode`, `OrbitMotionPreference`.
- `Configuration/MenuBarConfiguration.swift` — `MenuBarWidgetKind`, `MenuBarDisplayFormat`, ordered `MenuBarConfiguration`.
- `Configuration/WindowSwitcherConfiguration.swift` — Hotkey presets, layout/thumbnail/spacing/sort/monitor options (vertical glass stack default), optional `replaceCommandTab`, exclusions.
- `Configuration/UpdateModels.swift` — `OrbitReleaseNotes`, `OrbitUpdateManifest`, `OrbitUpdateNotice`, `UpdateCheckState`, `OrbitVersionComparator`.
- `Diagnostics/OrbitHostInfo.swift` — Chip, cores, Apple Silicon P/E topology, arch, OS & app version via public APIs.
- `Entitlements/FeatureRegistry.swift` — `OrbitFeature`, `EntitlementTier`, `LicenseState`, `EntitlementProviding`, `FeatureRegistry`.
- `Formatting/OrbitFormat.swift` — Shared percent, memory byte, and interval formatting.
- `Logging/OrbitLogger.swift` — Structured local `OSLog` logger (zero telemetry).
- `Monitoring/SystemSnapshot.swift` — `CPUTickCounters`, overflow-safe `CPUReading.fromDeltas`, `CoreCPUReading`, `MemoryPressureLevel`, `MemoryReading`, `GPUReading`, `SystemSnapshot`.
- `Monitoring/NetworkModels.swift` — `NetworkConnectionState`, `NetworkInterfaceSnapshot`, `NetworkReading`, wrap/reset-safe `NetworkRateMath`.
- `Monitoring/BatteryModels.swift` — `BatteryPowerSource`, `BatteryChargingState`, `KeepAwakeDuration`, `BatteryReading`.
- `Monitoring/DiskModels.swift` — `DiskVolumeSnapshot`, `DiskCategory`, `DiskItemRecord`, `DiskScanResult`, `DiskCleanupValidator`.
- `Monitoring/WindowModels.swift` — `SwitchableAppDescriptor`, `SwitchableWindowDescriptor`, `SwitcherLogic` filtering/sorting/stepping.
- `Monitoring/ProcessModels.swift` — `ProcessRecord`, `ProcessRunStatus`, `ProcessSortField`, `ProcessCPUMath`.
- `Monitoring/MetricHistoryBuffer.swift` — Bounded in-memory trend buffer for live Swift Charts.
- `Permissions/OrbitPermissions.swift` — `OrbitPermissionKind`, `OrbitPermissionState`, `OrbitPermissionSnapshot`.
- `Persistence/OrbitPreferencesStore.swift` — `OrbitPreferenceKey`, `OrbitPreferencesStore`, `UserDefaultsPreferencesStore`.
- `Persistence/MetricsHistoryStore.swift` — Zero-dependency SQLite3 persistent history store (WAL mode, retention & row cap, downsampling, nullable network/disk columns ready for M4).

### `ORBIT/DesignSystem/` (§5 — Dual-Theme Design System)
- `Colors/OrbitColors.swift` — Explicitly tuned Light & Dark surfaces, ink, accents, chart grid, and memory palette.
- `Typography/OrbitTypography.swift` — Semantic font scale (`display`, `pageTitle`, `metricLarge`, `keycap`, `monoValue`, etc.).
- `Themes/OrbitTheme.swift` — Spacing, radii, shadows, motion curves, and theme facade.
- `Icons/OrbitIcons.swift` — `OrbitMark` (fullColor / monochrome / appBadge), `OrbitMenuBarIcon` template renderer, `OrbitIconBadge`.
- `Charts/OrbitCharts.swift` — Swift Charts `OrbitTrendChart`, `OrbitRingGauge`, `OrbitSegmentedBar`, `OrbitMetricBar`.
- `Components/OrbitComponents.swift` — `OrbitCard` (standard/elevated/subtle), `OrbitPopoverSurface`, `OrbitSectionHeader`, `OrbitPill`, `OrbitKeycap`, Primary/Secondary/Destructive/Ghost button styles, `OrbitMotionScope`.
- `Components/OrbitStates.swift` — `OrbitEmptyState`, `OrbitErrorState`, `OrbitLoadingState`.
- `Components/VisualEffectBackground.swift` — Native `NSVisualEffectView` wrapper + `OrbitMenuBarRenderer` template SF Symbol status-bar image renderer.
- `MetricCard.swift` — Reusable KPI metric card with optional ring gauge & accessibility grouping.

### `ORBIT/Features/`
- `Overview/OverviewView.swift` — Live KPI cards, dual Swift Charts (`CPU activity`, `Memory usage`), local-sampling note.
- `SystemMonitoring/SystemMonitorView.swift` — KPI cards (CPU/RAM/GPU), SQLite historical range picker (`5m/1h/24h/7d`), per-core CPU grid with P/E topology, memory composition + pressure, VM/swap + GPU details.
- `SystemMonitoring/ProcessMonitorSection.swift` — Searchable/sortable `libproc` process table, inspection sheet, Open/Activate, and confirmed Quit/Force Quit dialogs.
- `WindowSwitcher/WindowSwitcherView.swift` — Live dual-mode apps/windows browser, hotkey/`⌘+Tab` badges, thumbnails, exclusions & permissions.
- `WindowSwitcher/SwitcherOverlayController.swift` — Instant floating `NSPanel` across Spaces/monitors w/ keyboard monitor & `ScreenCaptureKit` preview loading.
- `WindowSwitcher/SwitcherOverlayView.swift` — Frameless individual frosted glass pill stack (`compactList` default) + `Strip` / `Grid`, `⌥S` search capsule, `⌘M` mode toggle.
- `Updates/UpdateToastView.swift` & `UpdateToastController.swift` — Top-right frosted floating post-update / update-available notice beneath menu bar.
- `Updates/ReleaseNotesView.swift` — Native Release Notes window.
- `Network/NetworkView.swift` — Live ↓/↑ speeds, session totals, SQLite dual-series Swift Chart, interface list.
- `Battery/BatteryView.swift` — Charge ring, cycle/voltage/current diagnostics, desktop AC fallback, Keep-Awake `IOPMAssertion` timer.
- `DiskAnalyzer/DiskAnalyzerView.swift` — Volume KPIs, cancellable scan w/ progress, category breakdown, search/sort, safe Trash cleanup.
- `Onboarding/OnboardingView.swift` — Standalone 8-slide animated ORBIT frosted onboarding opening main app only on "Let's Go".
- `Settings/SettingsView.swift` — All 15 Master Prompt categories, live theme preview tiles, dynamic `FeatureRegistry` matrix, shortcuts, privacy, read-only permissions, host About info.

### `ORBIT/Services/`
- `CPUService/SystemMetricsCollector.swift` — Single Mach actor for aggregate & per-core CPU deltas (`host_processor_info` w/ `vm_deallocate`) coordinating memory & GPU reads.
- `MemoryService/MemoryMetricsService.swift` — VM statistics, purgeable/speculative pages, live `vm.swapusage`, and kernel memory pressure.
- `GPUService/GPUMetricsService.swift` — Metal device info & public `IOAccelerator` `PerformanceStatistics` (never fabricates values).
- `ProcessService/ProcessMonitorService.swift` — `libproc` process sampling using `mach_timebase_info` nanosecond conversion, icon lookup, activation, and protected termination.
- `NetworkService/NetworkMetricsService.swift` — `getifaddrs()` `AF_LINK` counters + `NWPathMonitor` status/type, reset/wrap-safe deltas.
- `BatteryService/BatteryMetricsService.swift` — `IOKit.ps` + `AppleSmartBattery` + `KeepAwakeController` (`IOPMAssertion`).
- `DiskService/DiskAnalyzerService.swift` — Cancellable, symlink-safe scanner + `DiskCleanupValidator`-guarded `trashItem`.
- `WindowDiscoveryService/RunningApplicationService.swift` — Live MRU tracking (`didActivateApplicationNotification`), app activation & quit.
- `WindowDiscoveryService/WindowDiscoveryService.swift` — `CGWindowListCopyWindowInfo`, AX title/raise/un-minimize/close, `ScreenCaptureKit` thumbnails.
- `HotkeyService/GlobalHotkeyService.swift` — Carbon `RegisterEventHotKey` + opt-in Accessibility `CGEventTap` for `⌘+Tab`.
- `UpdateService/OrbitUpdateService.swift` — Local post-update detection (`lastLaunchedAppVersion`) + optional HTTPS JSON manifest checker.
- `PermissionService/PermissionCheckService.swift` — Read-only `AXIsProcessTrusted()` & `CGPreflightScreenCaptureAccess()` checks.

### `ORBIT/Resources/`
- `Info.plist` — Bundle metadata, `LSApplicationCategoryType`, Apple Silicon native execution flag.
- `OrbitMark.svg` — Original vector orbital logo source.
- `AppIcon.iconset/` + `AppIcon.icns` — Generated macOS application icon assets.

### `Tests/OrbitCoreTests/`
- `FeatureRegistryTests.swift` — Free defaults, Pro unlocks, expired license fallback, custom matrix overrides.
- `OrbitCoreFoundationTests.swift` — CPU delta math/regression safety, memory/swap calculations, formatting, permissions, persistence.
- `OrbitMilestone2Tests.swift` — `MetricHistoryBuffer`, appearance/motion parsing, matrix completeness, 9 navigation sections.
- `OrbitMilestone3Tests.swift` — Memory pressure, GPU clamping/availability, process CPU math & sorting, menu-bar config ordering/persistence, host P/E topology, SQLite3 history lifecycle.
- `OrbitMilestone4Tests.swift` — Network wrap/reset math, battery desktop safety & bounds, disk volume math, `DiskCleanupValidator` security rules, formatting helpers, SQLite network/disk columns.
- `OrbitMilestone5Tests.swift` — Window candidate filtering, MRU/alphabetical/grouped sorting, search, step wrap-around, and switcher config round-trip/exclusions.

## Planned Modules Not Yet Created (Mapped to Upcoming Milestones)

| Spec Directory | Target Milestone |
|---|---|
| `ORBIT/Features/WindowManagement/` | Milestone 6 |
| `ORBIT/Services/ClipboardService/`, `ORBIT/Features/Clipboard/` | Milestone 7 |
| `Tests/IntegrationTests/` | Milestone 9 |
