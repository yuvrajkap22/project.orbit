# Development Plan

## Milestone 1 — Reference, Architecture & Foundation (Complete — 28 December 2026)

1. Read-only reference archive inspection (`Reference/` untouched, SHA-256 verified, logged in `Documentation/REFERENCE_INSPECTION.md`).
2. Native Apple Silicon Swift 6 foundation (zero third-party deps, `arm64`-only verified `.app` build script, `LSApplicationCategoryType`).
3. Core boundary modules (`Logging`, `Diagnostics`, `Permissions`, `Persistence`, `Formatting`, `Entitlements`, `Monitoring`).
4. Initial metrics, app switcher, menu bar & unit tests (overflow-safe CPU deltas, startup warm-up, live `vm.swapusage`, coalesced refresh).

## Milestone 2 — Branding, Dual-Theme Design System, Onboarding & Settings (Complete — 28 December 2026)

1. Modular `ORBIT/DesignSystem/` (`Colors`, `Typography`, `Themes`, `Icons`, `Charts`, `Components`, `States`, `MetricCard`).
2. Dual-appearance palettes (graphite Dark + cool-neutral Light with accessible deeper accents) and live theme preview tiles.
3. Custom menu-bar template icon (`OrbitMenuBarIcon`) matching `OrbitMark.svg` & `.icns`.
4. Reusable Swift Charts (`OrbitTrendChart`, `OrbitRingGauge`, `OrbitSegmentedBar`, `OrbitMetricBar`).
5. 6-step onboarding and 15-category Settings + full file-by-file directory mapping (`Documentation/DIRECTORY_AUDIT.md`).

## Milestone 3 — Core Monitoring & Menu-Bar Identity (Complete — 28 December 2026)

1. **Per-core CPU & Apple Silicon topology** — Mach `host_processor_info` with guaranteed `vm_deallocate` and P/E-core counts via `hw.perflevel0/1.physicalcpu` (without assuming core index order).
2. **Dedicated Memory Service & pressure** — extracted `MemoryMetricsService` with `kern.memorystatus_vm_pressure_level` (Normal/Warning/Critical), purgeable/speculative pages, and live `vm.swapusage`.
3. **Public-API GPU monitoring** — `GPUMetricsService` reading Metal device info + `IOAccelerator` `PerformanceStatistics` (utilization, renderer, tiler, in-use memory, recommended max working set). Honestly reports `Unavailable` if absent; never fabricates or substitutes CPU readings.
4. **Searchable/sortable Process Monitor** — `ProcessMonitorService` using `proc_listpids`, `proc_pidinfo(PROC_PIDTASKINFO)`, `proc_bsdinfo`, and `mach_timebase_info` conversion to nanoseconds (verified against wall clock on arm64!), with inspection sheet, Open/Activate, and confirmed termination/force quit (hard-protecting PID ≤ 1 and ORBIT itself).
5. **Local SQLite3 Historical Storage** — zero-dependency `MetricsHistoryStore` (WAL mode, indexed timestamps, configurable retention & row cap, downsampled `5m / 1h / 24h / 7d` queries, confirmed clear, nullable network/disk columns ready for M4).
6. **Customizable live inline menu-bar widgets** — ordered widget toggles (CPU, RAM, GPU), `Icon only / Compact / Expanded` formats, optional decimal place, live CPU sparkline, pressure pill, swap readout, top 5 processes, and quick dashboard navigation.
7. **Sleep/wake awareness** — fresh baseline refresh on `NSWorkspace.didWakeNotification`.

## Milestone 4 — Network, Battery/Power & Safe Disk Analyzer (Complete — 28 December 2026)

1. **Network monitoring** — `NetworkMetricsService` (`getifaddrs()` `AF_LINK` counters + `NWPathMonitor` status/type), 32-bit wrap & reset-safe delta math, session totals, sleep/wake baseline reset, SQLite throughput history, dual-series Swift Charts in `NetworkView`, and optional menu-bar `networkDown` / `networkUp` widgets.
2. **Battery & power analytics** — `BatteryMetricsService` (`IOKit.ps` + `AppleSmartBattery`), desktop AC safety, cycle count / voltage / current / condition / Low Power Mode, and `KeepAwakeController` (`IOPMAssertionCreateWithName` with configurable timer & guaranteed release on quit) in `BatteryView`.
3. **Advanced disk analyzer** — `DiskAnalyzerService` (APFS purgeable-aware `URLResourceValues`), cancellable categorized scan (Applications, Downloads, Documents, Caches, Temporary, Large Files ≥100 MB), strict symlink safety, `DiskCleanupValidator` blocking system-critical & traversal paths, recoverable `FileManager.trashItem` with explicit confirmation, Reveal in Finder & Copy Path in `DiskAnalyzerView`.
4. **Menu-bar popover & original animated onboarding polish** — removed cluttered switches from `MenuBarPopoverView`, kept single native frosted `.popover` surface with CPU/MEM/GPU gauges + live Network/Power/Storage strip + quick jumps; redesigned `OnboardingView` with distinct ORBIT orbital ambiance and purposeful Reduce-Motion-aware animations (standalone first-launch window opening the main app only on "Let's Go").

## Milestone 5 — Unified Global-Hotkey Switcher & Optional `⌘ + Tab` Replacement (Complete — 28 December 2026)

1. **Dual-mode unified switcher** — `RunningApplicationService` (live MRU via `NSWorkspace.didActivateApplicationNotification`, quit support) + `WindowDiscoveryService` (`CGWindowListCopyWindowInfo`, Accessibility `AXUIElement` title enrichment, un-minimize, raise & close via `⌘W`, strict ORBIT/helper/menu-bar exclusion).
2. **Optional live thumbnails (`ScreenCaptureKit`)** — `SCScreenshotManager.captureImage` gated strictly behind `CGPreflightScreenCaptureAccess()` (never triggers prompts automatically), cleared immediately on overlay dismissal.
3. **Instant zero-animation floating HUD (`SwitcherOverlayController` / `SwitcherOverlayView`)** — non-activating `.hudWindow` frosted `NSPanel` across all Spaces & full-screen apps (`Strip`, `Grid`, `List` layouts; multi-monitor placement; arrow/Tab/`⌘M`/`⌘Q`/`⌘W`/`⌘1..9`/`Esc`/live filter).
4. **Global hotkey & optional `⌘ + Tab` replacement (`GlobalHotkeyService`)** — Carbon `RegisterEventHotKey` (`⌥ Tab` default, conflict detection, zero permissions required) + opt-in Accessibility `CGEventTap` intercepting `⌘ + Tab` / `⌘ + ⇧ + Tab` (hold-to-cycle, release-`⌘`-to-commit, `Esc` cancel, timeout auto-recovery, guaranteed teardown).
5. **Full Settings §10.4 controls** — persisted `WindowSwitcherConfiguration` covering default mode, shortcut preset, optional `⌘+Tab` toggle, layout, thumbnail size, spacing, sorting, multi-monitor placement, thumbnails, off-screen windows, and app exclusions.

## Upcoming Milestones (6–10 + Post-M10 Redesign)

- **Milestone 6** — Window management & visual custom layout editor (snapping, corner zones, presets, saved layouts, shortcuts). **Design guard:** enforce tight outer-edge snap bands, dead-zone hysteresis, and intentional drag dwell time with live cancel-on-pullback so small/accidental window drags never trigger center/fullscreen layouts.
- **Milestone 7** — Privacy-first local clipboard history (text/rich text/images/URLs, search, pin/favorites, pause, password-manager exclusions, retention).
- **Milestone 8** — Full local entitlement & license verification interface (purchase restoration, offline handling, Pro gate UI).
- **Milestone 9** — Performance benchmarking (`PERFORMANCE_REPORT.md`), integration tests, sleep/wake & multi-display QA on Apple Silicon hardware.
- **Milestone 10** — Developer ID signing, hardened runtime, notarization readiness, custom `ORBIT.dmg` packaging & install verification.
- **Post-Milestone 10 — Full UI Redesign & Polish Pass** — Complete visual rebuild of views and interaction polish on top of the verified, modular services layer.
