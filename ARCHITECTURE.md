# Architecture

ORBIT is a native, local-first Apple Silicon macOS utility built with Swift 6, SwiftUI, AppKit, and public macOS system APIs (`Darwin`/Mach, `OSLog`, `ApplicationServices`, `CoreGraphics`). It has zero external third-party SwiftPM dependencies.

## Module Layers

- `ORBIT/Core/` (`OrbitCore` library target, links system `libsqlite3`, unit-tested independently)
  - `Configuration/` — navigation, switcher mode, appearance/motion enums, and `MenuBarConfiguration`.
  - `Diagnostics/` — `OrbitHostInfo` (chip, cores, Apple Silicon P/E topology, arch, macOS version, bundle version).
  - `Entitlements/` — `OrbitFeature`, `EntitlementTier`, `LicenseState`, `EntitlementProviding`, and configurable `FeatureRegistry`.
  - `Formatting/` — `OrbitFormat` helpers for percentages, memory bytes, and sampling intervals.
  - `Logging/` — `OrbitLogger` structured local logging via `OSLog` (zero telemetry).
  - `Monitoring/` — `CPUTickCounters`, overflow-safe `CPUReading.fromDeltas`, `CoreCPUReading`, `MemoryPressureLevel`, `MemoryReading`, `GPUReading`, `SystemSnapshot`, `ProcessRecord`, `ProcessCPUMath`, and `MetricHistoryBuffer`.
  - `Permissions/` — `OrbitPermissionKind`, `OrbitPermissionState`, and `OrbitPermissionSnapshot`.
  - `Persistence/` — `OrbitPreferenceKey`, `OrbitPreferencesStore`, `UserDefaultsPreferencesStore`, and SQLite3 `MetricsHistoryStore`.
- `ORBIT/Services/`
  - `CPUService/SystemMetricsCollector.swift` — single actor owning aggregate & per-core Mach CPU deltas (with `vm_deallocate`) and delegating memory & GPU reads in one snapshot.
  - `MemoryService/MemoryMetricsService.swift` — VM statistics, purgeable/speculative pages, live `vm.swapusage`, and kernel memory pressure.
  - `GPUService/GPUMetricsService.swift` — Metal device info & public `IOAccelerator` `PerformanceStatistics`.
  - `ProcessService/ProcessMonitorService.swift` — user-accessible `libproc` process sampling using `mach_timebase_info` nanosecond conversion, icon lookup, activation, and protected termination.
  - `WindowDiscoveryService/RunningApplicationService.swift` — running regular app enumeration (excluding ORBIT) and activation.
  - `PermissionService/PermissionCheckService.swift` — read-only `AXIsProcessTrusted()` and `CGPreflightScreenCaptureAccess()` checks without prompting on launch.
- `ORBIT/DesignSystem/` — complete dual-appearance design system:
  - `Colors/OrbitColors.swift`, `Typography/OrbitTypography.swift`, `Themes/OrbitTheme.swift`.
  - `Icons/OrbitIcons.swift` (`OrbitMark` variants, `OrbitMenuBarIcon` template image, `OrbitIconBadge`).
  - `Charts/OrbitCharts.swift` (`OrbitTrendChart`, `OrbitRingGauge`, `OrbitSegmentedBar`, `OrbitMetricBar` using Swift Charts).
  - `Components/OrbitComponents.swift` & `Components/OrbitStates.swift` (cards, popovers, pills, keycaps, button styles, empty/error/loading states, reduced-motion scope).
  - `MetricCard.swift`.
- `ORBIT/Features/` — modular feature screens (`Overview`, `SystemMonitoring`, `WindowSwitcher`, `Settings`, `Onboarding`).
- `ORBIT/App/` — `OrbitApp`, `OrbitAppModel` (coalesced async refresh, bounded `MetricHistoryBuffer`, persisted sampling interval, warmup tick), and `OrbitRootView` (including `MenuBarSummary` with proper window reopen via `openWindow(id: "main")`).

See [Documentation/DIRECTORY_AUDIT.md](Documentation/DIRECTORY_AUDIT.md) for the complete file-by-file mapping against the master specification.
