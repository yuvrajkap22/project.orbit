# Orbit Phase 1 (`v1.1.8`) Engineering & Testing Report

**Date:** 2026-12-29  
**Target:** Native Apple Silicon macOS utility (`arm64`, macOS 14+, Swift 6, zero third-party deps)  
**Test Environment:** Apple M2 (8-core), 16 GB RAM, macOS 27.3 (Build 26C62), Raycast running (`PID 38542`)  
**Status:** Implemented, unit-tested, built, signed (`Apple Development: yuvrajkap22@gmail.com (49VX3VVX9N)`), and installed to `/Applications/ORBIT.app`. Ready for final user hotkey verification and Phase 2 handoff.

---

## 1. Defects Verified & Fixed

| # | Defect | Root Cause in Code | Fix Applied |
|---|---|---|---|
| 1 | **Wrong snap target** | `WindowManagementService.frontmostNonOrbitApp()` fell back to `NSWorkspace.shared.runningApplications.first { ... }`, picking an arbitrary app when Orbit was frontmost. | Reused `RunningApplicationService` (`NSWorkspace.didActivateApplicationNotification`) to track `lastActiveNonOrbitPID` and exposed `lastActiveNonOrbitApplication()`. Returns `.noTargetApp` instead of guessing an arbitrary app. |
| 2 | **No global access** | `GlobalHotkeyService` only registered switcher hotkeys (`'ORBT'` IDs `1`/`2`). `WindowManagementConfiguration` had no hotkey bindings. `SettingsView` hardcoded `"⌃ ⌥ ← / →"` with an `"Active"` badge. `MenuBarPopoverView` had no snap controls. | Added `WindowSnapHotkeyBinding` (5 defaults: `⌃ ⌥ ←`, `⌃ ⌥ →`, `⌃ ⌥ ↑`, `⌃ ⌥ ↓`, `⌃ ⌥ ↩`, plus recordable custom slots), Carbon registration (`'ORBS'` signature), conflict detection (`OSStatus`, switcher clash, duplicate snap clash), an inline **Window Snap** drawer in `MenuBarPopoverView`, and live status badges in `Settings → Shortcuts`. |
| 3 | **Multi-monitor layout bug** | `applyLayout(...)` always used `NSScreen.main` and filtered only `isOnScreen && pid != getpid()`, moving windows from all displays onto one screen. | Added pure `WindowSnapMath.axToAppKit`, `bestScreenIndex` (largest intersection area, midpoint fallback), and `windowsOnScreen`. `applyLayout` now targets the focused window's display and moves only windows already on that display. |
| 4 | **Wrong-window fallback** | `matchAXWindow` returned `bestDist < 24 ? best : axWindows.first`. `setFocusedWindowFrame` also fell back to `kAXWindowsAttribute.first`. | Added pure `WindowSnapMath.matchWindowIndex` returning `nil` on mismatch (never index `0`). `focusedOrMainAXWindow` reads `kAXFocusedWindowAttribute` → `kAXMainWindowAttribute` only. |
| 5 | **Invisible Accessibility & snap errors** | `OrbitAppModel` set `lastError`, which `SettingsView` never rendered. | Added typed `WindowManagementOutcome`, published `windowMgmtFeedback`, and rendered inline messages + **Open Accessibility Settings** button (`PermissionCheckService.requestAccessibility()`) in both Settings and the menu bar popover. |
| 6 | **Carbon hotkey churn** | `refreshPermissions()` unconditionally unregistered and re-registered all Carbon hotkeys on window/tab/popover focus. | Added signature checks in `GlobalHotkeyService` and gated reconfiguration in `OrbitAppModel.refreshPermissions()` to run only when Accessibility or Screen Recording state changes. |
| 7 | **Hotkey recorder self-interception** | Pressing an already-bound Orbit snap shortcut while recording was swallowed by Carbon before the local `NSEvent` monitor saw it. | Added `setSnapHotkeysSuspended(_:)` wired into `SnapHotkeyRecorderButton` start/stop recording. |
| 8 | **Missing visual feedback & motion** | Snapping moved the window instantaneously with no preview highlight, hover/press feedback, or applied confirmation. | Added `WindowSnapPreviewOverlay` (click-through translucent `Orbit Bento` highlight animating smoothly to the target frame), animated hover/press snap tiles, animated `Applied` pill feedback on layout presets, and animated feedback banners (all respecting `Reduce Motion` and `OrbitAnimationSpeed`). |

---

## 2. Files Changed

- **[WindowManagementConfiguration.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Core/Configuration/WindowManagementConfiguration.swift)** — `WindowSnapHotkeyBinding`, `WindowManagementOutcome`, backward-compatible JSON migration (`hotkeysEnabled`, `snapHotkeys`), conflict helpers, and pure `WindowSnapMath` geometry/matching helpers.
- **[RunningApplicationService.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Services/WindowDiscoveryService/RunningApplicationService.swift)** — Tracks `lastActiveNonOrbitPID` from existing `NSWorkspace.didActivateApplicationNotification` observer; adds `lastActiveNonOrbitApplication()`.
- **[WindowManagementService.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Services/WindowManagementService/WindowManagementService.swift)** — Typed outcomes, strict AX matching, multi-monitor filtering, triggers `WindowSnapPreviewOverlay` on success.
- **[WindowSnapPreviewOverlay.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Services/WindowManagementService/WindowSnapPreviewOverlay.swift)** *(new)* — Click-through floating `NSWindow` preview with spring/cubic-bezier animation honoring `Reduce Motion` and `OrbitAnimationSpeed`.
- **[GlobalHotkeyService.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Services/HotkeyService/GlobalHotkeyService.swift)** — Shared Carbon handler (`'ORBT'` + `'ORBS'`), `SnapHotkeyStatus`, signature deduplication, suspension while recording, and `OSLog` fire logging (`Carbon snap hotkey fired: ...`).
- **[OrbitAppModel.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/App/OrbitAppModel.swift)** — `snapHotkeyStatuses`, `windowMgmtFeedback`, `lastActiveTargetAppName`, `setSnapHotkeysSuspended(_:)`, outcome logging to `OrbitLogger.switcher`, and guarded `refreshPermissions()`.
- **[MenuBarPopoverView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/App/MenuBarPopoverView.swift)** — Inline **Window Snap** drawer (mutually exclusive with Clipboard drawer), animated `MenuBarSnapTileButton`, `Applied` pill animation, Accessibility prompt button, target app badge.
- **[SettingsView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Settings/SettingsView.swift)** — Accessibility row + Open Settings button, live target app display, dismissible feedback banner, global snap hotkeys toggle, `QuickSnapTileButton` animations, `SnapHotkeyRecorderButton` (Esc cancels, Delete clears, suspends active snap hotkeys), conflict pills, Reset Defaults, real **Shortcuts** tab statuses.
- **[OrbitMilestone6Tests.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/Tests/OrbitCoreTests/OrbitMilestone6Tests.swift)** — 5 new unit tests.

*(Note: pre-existing unrelated local modifications in `Scripts/build-dmg.sh` to hide `.background`/`.fseventsd` in the DMG were left untouched.)*

---

## 3. Automated Verification

- **`swift test`:** **52 / 52 passed**, `0` failures (`~0.02s`).
  - `testAXAndAppKitCoordinateRoundTrip`
  - `testBestScreenIndexHandlesMultiMonitorAndEdgeStraddling`
  - `testMatchWindowIndexNeverFallsBackToFirstWindow`
  - `testWindowsOnScreenFiltersToTargetDisplayAndExcludesOrbit`
  - `testWindowManagementConfigMigratesLegacyJSONAndDetectsHotkeyConflicts`
- **`Scripts/build-app.sh`:** Release `arm64` build succeeded, signed with `Apple Development: yuvrajkap22@gmail.com (49VX3VVX9N)`, `codesign --verify --deep --strict` passed, installed to `/Applications/ORBIT.app`.

---

## 4. Live Testing Evidence (`OSLog`)

1. **Why initial test didn't fire hotkeys:**
   - `/Applications/ORBIT.app` was still `v1.1.7` (built Dec 29 02:29) before Phase 1 was installed.
   - `UserDefaults` (`com.orbit.utility`) had `windowManagementConfiguration = {"customLayouts":[],"windowGapPoints":8,"enabled":false}`.
2. **After enabling and installing Phase 1:**
   - All 6 Carbon hotkeys registered cleanly **once** with `noErr` (zero duplicate churn, zero `OSStatus` conflicts):
     - `⌥ Tab`, `⌃ ⌥ ←`, `⌃ ⌥ →`, `⌃ ⌥ ↑`, `⌃ ⌥ ↓`, `⌃ ⌥ ↩`.
   - User-triggered clicks verified real AX resizing (`17:08:15 – 17:08:30`):
     - `Left Half`, `Right Half`, `Top Half`, `Bottom Half`, `Center`, `Maximize` all logged `applied ... to 1 window(s)`.

---

## 5. Known Limitations & Open Bugs

1. **App quit (`⌘ Q`) vs window closed (`⌘ W`):**
   - Closing Orbit's main window (`⌘ W`) keeps Orbit alive in the background/menu bar so global hotkeys continue working.
   - **No macOS app can receive global hotkeys after being quit (`⌘ Q`)** — the process must be running (as a background menu-bar app, optionally with **Show icon in Dock** off and **Launch at Login** on).
2. **High-priority `CGEventTap` interception (e.g., Raycast):**
   - `Raycast` (`PID 38542`, `Raycast Accessibility.xpc`) is running on the test Mac. If Raycast or another utility intercepts `⌃ ⌥ ←/→` with a `CGEventTap`, Carbon `RegisterEventHotKey` still returns `noErr` even though the event never reaches Orbit.
   - Phase 1 now logs `Carbon snap hotkey fired: <action>` whenever Carbon receives the key, making interception immediately diagnosable via:
     `/usr/bin/log show --last 2m --predicate 'subsystem == "com.orbit.utility"' --info`
3. **Unverified manual checks (macOS blocks synthetic `osascript` keystrokes; `cua-driver` not installed):**
   - Pressing `⌃ ⌥ ←/→/↑/↓/↩` physically with Orbit's popover closed and Safari focused.
   - Dual-monitor layout isolation (two physical displays connected).
   - Revoked Accessibility permission flow (banner + **Open Accessibility Settings** button).
   - Reassigning an already-bound shortcut via `SnapHotkeyRecorderButton`.
4. **Still pending from Phase 1 / future polish:**
   - `Info.plist`, `updates.json`, and `CHANGELOG.md` are still at `1.1.7` (waiting for Phase 1 approval before bumping to `1.1.8` / tagging / releasing).
   - Multi-window `applyLayout` no longer triggers the single-rect `WindowSnapPreviewOverlay` (removed so it never misleads by highlighting the entire display; single-window snaps keep the exact target-frame preview).
   - Per-window animation of another app's frame is not supported by public macOS Accessibility APIs (only the preview overlay animates; the target window jumps cleanly to its final AX rect).

---

## 6. Handoff Notes for Phase 2 (`v1.1.9` — Data Accuracy & Safety)

Next phase scope (do **not** start until Phase 1 is approved):
- **Disk (`Services/DiskService/DiskAnalyzerService.swift`):** Recursive large-file discovery (`>= 100 MB`), remove silent 25,000-entry cap (or label `"at least X"`), include hidden files, never follow symlinks, cancellable off-main-thread progress ignoring stale cancelled updates, no double-counting.
- **History (`Core/Persistence/MetricsHistoryStore.swift`):** Keep raw samples for 24 h + 1-minute averages for older data so 7d/30d ranges are real; disable chart ranges exceeding selected retention.
- **Clipboard (`Services/ClipboardService/ClipboardMonitorService.swift`):** CryptoKit AES-GCM encryption with Keychain key, safe migration of existing JSON, corrupt-file backup (never overwrite with empty list), flush on quit, 1.5 s excluded-app grace window, concealed-type check kept, 5 MB image limit stored as separate files, 200 MB total cap, notify user when an item is skipped.
- **Reminder:** Generate `Documentation/PHASE_2_REPORT.md` in the same format after Phase 2 implementation and testing.
