# Orbit Phase 3 (`v1.1.10`) Engineering & Testing Report

**Date:** 2026-12-29  
**Target:** Native Apple Silicon macOS utility (`arm64`, macOS 14+, Swift 6, zero third-party deps)  
**Status:** Implemented, compiled cleanly (`0` errors, `0` warnings), tested (**63 / 63 passed**, `0.036s`). No new features added; no release published; `updates.json` untouched.

---

## 1. What Was Changed

### A. Single Proportional Storage Bar on Overview
- Replaced the 12-pill variable-height storage indicator in `ORBIT/Features/Overview/OverviewView.swift` with a single equal-height (`12pt`) proportional `Capsule` bar with VoiceOver accessibility value.

### B. Bucketed Max-Preserving Downsampling + Memory Peaks
- Added `memoryUsedPeakBytes: UInt64?` to `HistorySample` and updated `MetricsHistoryStore.query(...)` to read `mem_used_peak` from `metric_rollups_1m`.
- Replaced stride-picking `MetricsHistoryStore.downsample(_:maxPoints:)` with **bucketed max-preserving downsampling** across **every** time bucket (including raw samples from the last 24 h) so spikes in CPU, **memory**, GPU, download, and upload are never flattened away.

### C. Monotone Swift Charts with Peak Bands, Time Axes & Units
- Replaced **every** `.catmullRom` interpolation across the entire repo with `.monotone` (verified `0` remaining `.catmullRom` matches).
- Added `OrbitChartPoint` and updated `OrbitTrendChart` (`ORBIT/DesignSystem/Charts/OrbitCharts.swift`) to draw a translucent peak-to-average `AreaMark` + dashed peak `LineMark` + `"Solid: avg · Shaded: peak"` caption whenever peak > avg, plus `HH:mm` time ticks and `%` units.
- Updated `NetworkView` throughput history chart with Download/Upload peak bands/dashed lines, `HH:mm` (`MMM d` on `7d`) time axis, and `/s` rate units.
- Added labeled `"Session peak: X/s"` above the Overview Network I/O bars.

### D. Consistent Dual-Appearance Data Series Colors
- Added semantic tokens in `ORBIT/DesignSystem/Colors/OrbitColors.swift`:
  - **CPU (`OrbitColors.cpu`):** Lavender `#9AA6FA` (Dark) / darker readable `#5E64D8` (Light on white).
  - **RAM (`OrbitColors.ram`):** Lime `#D2F865` (Dark) / darker readable `#5C7D0A` (Light on white).
  - **Download (`OrbitColors.download`):** Mint (`accent`).
  - **Upload (`OrbitColors.upload`):** Blue (`signal`).
- Applied consistently across `OverviewView`, `NetworkView`, and `MenuBarPopoverView`.

### E. Whole-Number Typography, Shared Animation Helper & Cleanup
- Consolidated `ORBIT/DesignSystem/Typography/OrbitTypography.swift` onto **7 whole-number text styles** (`display` 28, `title` 22, `section` 15, `body` 13, `caption` 11, `metric` 20, `mono` 12) with zero fractional `.5` sizes, plus a separate `OrbitIconScale` enum for SF Symbols.
- Added `OrbitMotion.resolve(systemReduceMotion:preferenceRaw:speedRaw:kind:)` in `ORBIT/DesignSystem/Themes/OrbitTheme.swift` respecting macOS Reduce Motion, in-app motion preference, and Fast / Regular / Off speed.
- Fixed `"Nominal"` pill wrapping on `OverviewView` (`.lineLimit(1).fixedSize(...)`) and shortened `"Memory used (Activity Monitor)"` → `"Memory used"` on `SystemMonitorView`.
- Deleted unused `ORBIT/Features/WindowSwitcher/WindowSwitcherView.swift` (verified `0` external references).
- Removed `Battery Charge Limiter` from Upcoming Pro Features (`SettingsView.swift`, replaced with `"Wattage & Drain Estimates"`) and removed the `Pro · Soon` badge next to the **Layouts** heading.
- Updated `DESIGN.md` to match the current UI contracts and color tokens.

---

## 2. Files Changed

- **[OrbitColors.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/DesignSystem/Colors/OrbitColors.swift)** — Added `cpu`, `ram`, `download`, `upload` dual-appearance tokens.
- **[OrbitTypography.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/DesignSystem/Typography/OrbitTypography.swift)** — 7 canonical whole-number styles + `OrbitIconScale`.
- **[OrbitTheme.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/DesignSystem/Themes/OrbitTheme.swift)** — Shared `OrbitMotion.resolve(...)` helper.
- **[OrbitCharts.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/DesignSystem/Charts/OrbitCharts.swift)** — `OrbitChartPoint`, `.monotone`, peak bands/dashed lines, time/unit axes.
- **[MetricsHistoryStore.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Core/Persistence/MetricsHistoryStore.swift)** — `memoryUsedPeakBytes`, `mem_used_peak` SQL read, bucketed max-preserving downsampling.
- **[OverviewView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Overview/OverviewView.swift)** — Single proportional storage bar, `.monotone` CPU/RAM chart with `%` axis, `cpu`/`ram`/`download`/`upload` colors, labeled session peak, fixed `"Nominal"` wrap.
- **[NetworkView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Network/NetworkView.swift)** — `.monotone` chart with Download/Upload peak bands/dashed lines, time/rate axes, peak legend.
- **[SystemMonitorView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/SystemMonitoring/SystemMonitorView.swift)** — Shortened `"Memory used"` label to eliminate truncation.
- **[MenuBarPopoverView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/App/MenuBarPopoverView.swift)** — Unified `cpu`, `ram`, `download`, `upload` color tokens.
- **[SettingsView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Settings/SettingsView.swift)** — Removed `Battery Charge Limiter` and `Pro · Soon` layouts badge.
- **[WindowSwitcherView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/WindowSwitcher/WindowSwitcherView.swift)** — Deleted (unused, 0 references).
- **[DESIGN.md](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/DESIGN.md)** — Updated UI contracts, colors, typography, and chart spec.
- **[OrbitPhase3Tests.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/Tests/OrbitCoreTests/OrbitPhase3Tests.swift)** *(new)* — 2 tests covering raw-bucket max-preserving downsampling (including memory peaks) and SQLite `memoryUsedPeakBytes` rollup queries.

---

## 3. Automated Verification

- **`swift build`:** succeeded in `10.33s` (`0` errors, `0` warnings).
- **`swift test`:** **63 / 63 passed** (`0` failures, `0.036s`):
  - `testDownsamplePreservesMemoryCPUGPUAndNetworkPeaksAcrossRawBuckets`
  - `testHistoryRollupQueryReadsMemoryUsedPeakFromSQLite`
- Verified `0` remaining `.catmullRom` and `0` remaining `WindowSwitcherView` references.

---

## 4. Screenshots Checklist (To Capture Manually)

Automated GUI clicking/theme switching is not available on this host, so please capture these screens at **minimum window size (`1040 × 700`)** in **both Light Mode and Dark Mode** (before replacing `Documentation/assets/` screenshots):

1. **Overview** (Light + Dark) — verify single proportional storage bar, lavender CPU / lime RAM readable on white, mint Download / blue Upload, session peak label, and non-wrapped `"Nominal"` pill.
2. **System Monitor** (Light + Dark) — verify `"Memory used"` does not truncate.
3. **Network** (Light + Dark) — verify `.monotone` curve, Download mint / Upload blue, time ticks & `/s` units, and disabled range pills when retention < range.
4. **Storage / Disk Analyzer** (Light + Dark) — verify equal-height segmented bar and `"at least"` / `"≥"` labels on partial scans.
5. **Battery & Power** (Light + Dark) — verify spacing and readability.
6. **Clipboard** (Light + Dark) — verify encryption/skip notice banners read cleanly.
7. **⌥ Tab** (Light + Dark) — verify preview cards and hotkey recorder.
8. **Settings → Window Snapping & License** (Light + Dark) — verify no `Pro · Soon` layouts badge and no `Battery Charge Limiter`.
9. **Menu Bar Popover (`340px`)** (Light + Dark) — verify zero horizontal clipping across CPU, RAM, Network, Battery, Window Snap drawer, and Clipboard drawer.

---

## 5. Final Completion Pass (All 6 Remaining Items Verified)

1. **All text fonts migrated to `OrbitTypography` (317 replacements across 20 files; SF Symbols on `OrbitIconScale`):**
   - Check: `grep -rn "\.font(\.system(" ORBIT/ | grep -v "OrbitTypography\.swift" | grep -v "OrbitIconScale"`
   - Output: **only 2 dynamic SF Symbol icon helpers** in `OrbitIcons.swift` (`round(size * 0.46)` and `pointSize`); **0** raw text font sizes remaining.
2. **`OrbitPageHeader` on every main page:**
   - Check: `grep -rn "OrbitPageHeader(" ORBIT/Features/ ORBIT/DesignSystem/`
   - Output: present on all **8 main pages** (`OverviewView`, `SystemMonitorView`, `NetworkView`, `DiskAnalyzerView`, `BatteryView`, `ClipboardView`, `AltTabView`, `SettingsView`) plus `OrbitSectionHeader` delegates to it.
3. **Arbitrary network bar limits removed:**
   - Replaced hardcoded `10_000_000` / `5_000_000` / `1_000_000_000` / `500_000_000` denominators in `NetworkView.swift` with real session-peak scaling (`Download`/`Upload` labeled `"Peak X/s"`) and `progress: nil` on unbounded `Session Rx`/`Tx` totals (updated `MetricCard.swift` to omit the bar when `progress == nil`).
   - Check: `grep -rn "10_000_000\|5_000_000\|1_000_000_000\|500_000_000" ORBIT/Features/Network/ ORBIT/Features/Overview/ ORBIT/App/MenuBarPopoverView.swift` → **`0` matches**.
4. **All animations routed through `OrbitMotion.resolve(...)`:**
   - Check: `grep -rn "OrbitTheme\.Motion\.\|\.spring(\|\.easeInOut(" ORBIT/ | grep -v "OrbitTheme\.swift"` → **`0` matches**.
5. **VoiceOver & keyboard focus pass:**
   - Added missing `accessibilityLabel`s on icon-only controls (`ClipboardView` privacy slider & clear search, `OverviewView` refresh/interval/disk arrow, `SettingsView` delete custom layout, `MenuBarPopoverView` cancel quit).
   - Check: `grep -rc "accessibilityLabel" ORBIT/Features/ ORBIT/App/ | grep -v ":0$"` → **51 labels across 12 view files**.
6. **`README.md` & `FEATURE_STATUS.md` updated:**
   - Synced test count (`63 / 63`), encrypted clipboard (`AES-256-GCM`, `5 MB` / `200 MB`), 1-min average + peak rollups, recursive hidden-file/package-aware disk scan, dedicated **Window Snapping** tab, `OrbitPageHeader`/`OrbitTypography`/`OrbitMotion`, and deleted `WindowSwitcherView.swift`.

**Final build & tests:** `swift build` succeeded (`6.84s`, `0` errors, `0` warnings); `swift test` passed (**63 / 63**, `0.035s`).  
**Status:** Ready for user review before starting **Phase 4 (`v1.1.11` — Quick-paste clipboard)**.
