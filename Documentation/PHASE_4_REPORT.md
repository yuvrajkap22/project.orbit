# Orbit Phase 4 (`v1.1.11`) Engineering & Testing Report

**Date:** 2026-12-29  
**Target:** Native Apple Silicon macOS utility (`arm64`, macOS 14+, Swift 6, zero third-party deps)  
**Status:** Implemented, compiled cleanly (`0` errors, `0` warnings), tested (**67 / 67 passed**, `0.031s`), installed to `/Applications/ORBIT.app` (`PID 75228`). No release published; no extra features added.

---

## 1. What Was Implemented

1. **Non-activating keyable Quick-Paste panel (`QuickPasteOverlayController.swift`):**
   - Uses `QuickPastePanel` (`[.borderless, .nonactivatingPanel]`, `canBecomeKey = true`, `canBecomeMain = false`) so typing in the search field works without deactivating the target app.
   - Captures `NSWorkspace.shared.frontmostApplication` **at the exact moment the shortcut fires**.
   - **Auto-paste safety (no auto-paste toggle):**
     - If `AXIsProcessTrusted() == true` and target is a live non-Orbit app: dismisses, activates target, yields `70 ms`, verifies the target actually gained focus, and posts a single `⌘ V` (`CGEvent`). If refocus failed, reopens with a copy-only notice — **never** pastes into another app.
     - If **Orbit itself** was active: copies only, shows `"Copied to clipboard (Orbit was active)."` for `1.4 s`, never sends `⌘ V`.
     - If the target app **quit** or couldn't be focused: copies only and keeps the overlay open briefly with an explicit notice.
     - If **Accessibility is not granted**: copies only, keeps the overlay open (`2.6 s`) with `"Copied to clipboard. Grant Accessibility to auto-paste."` and an **Open Settings** button (`PermissionCheckService.requestAccessibility()`).
2. **Bidirectional Carbon shortcut conflict checks (`GlobalHotkeyService.swift`):**
   - Registered default **`⌃ ⌥ V`** (`'ORBC'` signature, ID `200`, `kVK_ANSI_V = 9`).
   - Quick-Paste checks conflicts against switcher, all window-snap bindings, and OS `OSStatus`.
   - Window-snap hotkey registration also checks conflicts against the active Quick-Paste binding (`.conflictWithQuickPaste`).
   - Includes `setQuickPasteHotkeySuspended(_:...)` and backward-compatible JSON migration in `ClipboardConfiguration`.
3. **Off-main-thread encrypted image thumbnail cache (`ClipboardMonitorService.swift`):**
   - `requestThumbnail(for:)` decrypts and decodes `NSImage` off the main thread (`Task.detached(priority: .utility)`) into a bounded in-memory cache (`<= 60` entries).
   - Cleared on **Clear Everything** (`clearHistory(keepPinned: false)`) and pruned on individual delete/eviction.
   - Used in both `QuickPasteOverlayView` and `ClipboardView`.
4. **UI (`QuickPasteOverlayView.swift` & `SettingsView.swift`):**
   - Uses `OrbitTypography`, `OrbitIconScale`, `OrbitColors`, and `OrbitMotion`-compatible flat `Orbit Bento` styling.
   - Search auto-focus, `↑`/`↓` arrow navigation with wrap-around (`ClipboardQuickPasteLogic.moveSelection`), `Return` to paste/copy, `Esc` to close, pinned items first (`ClipboardLogic.filterAndSort`), empty & encrypted-storage error states (with **Retry**), Light & Dark appearance.
   - Replaced static `"⌥ ⇧ V"` shortcut row in **Settings → Shortcuts** with the live **Quick-Paste Clipboard Overlay** status (`Active`, `Conflict`, or `Off`).

---

## 2. Files Changed

- **[ClipboardModels.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Core/Monitoring/ClipboardModels.swift)** — `quickPasteEnabled`, `quickPasteHotkey` (`⌃ ⌥ V` default + backward-compatible decoding), `ClipboardQuickPasteLogic.moveSelection`.
- **[GlobalHotkeyService.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Services/HotkeyService/GlobalHotkeyService.swift)** — `'ORBC'` Quick-Paste hotkey, bidirectional conflict checks, suspension, `OSLog` fire logging.
- **[ClipboardMonitorService.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Services/ClipboardService/ClipboardMonitorService.swift)** — `thumbnailCache` (`<= 60` in-memory), `requestThumbnail(for:)`, cache clearing on delete / `Clear Everything`.
- **[QuickPasteOverlayController.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Clipboard/QuickPasteOverlayController.swift)** *(new)* — non-activating keyable panel, target capture, safe `⌘ V` / copy-only notices.
- **[QuickPasteOverlayView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Clipboard/QuickPasteOverlayView.swift)** *(new)* — search, pinned-first rows, lazy thumbnails, empty/error states, AX button, Light/Dark support.
- **[ClipboardView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Clipboard/ClipboardView.swift)** — switched thumbnails to async in-memory `thumbnailCache`.
- **[OrbitAppModel.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/App/OrbitAppModel.swift)** — `quickPasteOverlay`, `quickPasteStatus`, `reconfigureSecondaryHotkeys()`.
- **[SettingsView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Settings/SettingsView.swift)** — `.conflictWithQuickPaste` pill + live Quick-Paste row in **Settings → Shortcuts**.
- **[OrbitPhase4Tests.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/Tests/OrbitCoreTests/OrbitPhase4Tests.swift)** *(new)* — 4 unit tests.

---

## 3. Automated & Live Verification

- **`swift test`:** **67 / 67 passed** (`0` failures, `0.031s`), including 4 new tests in `OrbitPhase4Tests`.
- **`Scripts/build-app.sh`:** Release `arm64` build succeeded (`33.82s`, zero warnings), signed with `Apple Development: yuvrajkap22@gmail.com (49VX3VVX9N)`, old app moved to `~/.Trash/`, installed to `/Applications/ORBIT.app` (`INSTALL OK`).
- **Live `OSLog`:** All 7 Carbon hotkeys registered once cleanly with `noErr`:
  - `⌥ Tab`, `⌃ ⌥ ←`, `⌃ ⌥ →`, `⌃ ⌥ ↑`, `⌃ ⌥ ↓`, `⌃ ⌥ ↩`, **`⌃ ⌥ V`**.

---

## 4. What Could Not Be Tested Automatically (Manual Checks)

Because macOS blocks synthetic `osascript` keystrokes (`error 1002`) and `cua-driver` is not installed:
1. Pressing **`⌃ ⌥ V`** in Safari/Notes/TextEdit, typing to search, `↑`/`↓` navigating, and hitting `Return` to confirm real auto-paste.
2. Opening **`⌃ ⌥ V`** while Orbit itself is frontmost → confirming copy-only message and no `⌘ V`.
3. Denying Accessibility → pressing `Return` → confirming overlay stays open with the **Open Settings** button and copies without pasting.
4. Quitting the captured target app while the overlay is open → confirming copy-only notice.
5. Testing encrypted image thumbnail rendering inside the overlay (and verifying cache clears after **Clear Everything**).
6. Visual check in both **Light** and **Dark** mode.
