# Orbit Phase 5 (`v1.1.12` pending) Engineering & Testing Report

**Date:** 2026-12-30  
**Target:** Native Apple Silicon macOS utility (`arm64`, macOS 14+, Swift 6, zero third-party deps)  
**Status:** Implemented (including follow-up fixes from live testing), compiled cleanly (`0` errors, `0` warnings), **79 / 79 tests passed**, installed to `/Applications/ORBIT.app` (`PID 48793`).  
**Version state:** `ORBIT/Resources/Info.plist` remains at **`1.1.11` (Build `11`)**. No release published; `updates.json` untouched (still `v1.1.7`); no extra unrequested features added.

---

## 1. Core Phase 5 — Developer Cache Cleanup

1. **Allow-listed Developer Cache Validator & Scanner (`ORBIT/Core/Monitoring/DeveloperCacheModels.swift`):**
   - Strictly limited to **3 cleanable cache roots** relative to an **injectable `homeURL`**:
     - **Xcode DerivedData:** `Library/Developer/Xcode/DerivedData` (blocks on `Xcode`, `xcodebuild`, `swift-build`, `swift-frontend`, or `.../Xcode.app/Contents/MacOS/Xcode`)
     - **npm Cache:** `.npm/_cacache` (blocks on `npm` / `npx` via executable & `argv` inspection; does **not** block unrelated Node / Electron apps)
     - **Homebrew Cache:** `Library/Caches/Homebrew` (blocks on `brew`, `/Library/Homebrew/` executables including portable Ruby, and `bash`/`sh`/`zsh`/`ruby` invoking `brew.sh` / `brew.rb` / `.../bin/brew`)
   - **Direct children only:** `DeveloperCacheValidator.isSafeDirectChildToTrash(path:kind:homeURL:customLocationOverrides:)` rejects roots themselves, nested grandchildren, `../` and `./` traversal, relative/empty paths, missing paths, system prefixes (`/System`, `/Library`, `/usr`, `/bin`, `/sbin`, `/dev`, `/etc`, `/var/db`, `/private/etc`, `/private/var/db`, `/Cores`, `/opt`, `/Applications`), Docker's `Docker.raw`, and any symbolic link (via `lstat`).
   - **Symlink & custom-location detection:** Inspects every path component strictly beneath `homeURL` up to each cache root via `lstat` (avoiding `/var -> /private/var` temp-dir false positives). Reports `.unsupportedSymlink` or `.unsupportedCustomLocation` with `"Symlinked or custom cache location isn't supported."` instead of showing `"no caches"`.
   - **Collapsed symlink summary & safe broken-link check:**
     - Confirmed empirically on this Mac: all **91 / 91** entries in `~/Library/Caches/Homebrew` are symlinks pointing into `downloads/`, and **all 91 / 91** are broken.
     - `checkSymlinkBrokenInsideRoot(symlinkURL:rootURL:)` checks `lstat` **only** when the lexical link target (normalized via `NSString.standardizingPath`, using `symlinkURL.deletingLastPathComponent().path` to avoid `/var` vs `/private/var` mismatches) stays strictly inside the cache root. Targets outside the cache root are never touched and return `nil`.
     - UI renders selectable files/folders first, shows `"No removable items found in this cache."` when none exist, and collapses symlinks into **one line** (e.g., `"91 Homebrew shortcuts (not removable here · 91 broken)"`). All symlinks remain unselectable.
   - **Read-only Docker inspection:** `DeveloperCacheScanner.inspectDockerDisk(homeURL:)` inspects `Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw` and `.../0/Docker.raw` read-only (skips/flags symlinks; never selectable or trashable).
   - **Honest copy constants:** `"Moved to Trash. Empty Trash to reclaim space."` (never claims space was freed).

2. **Real Running-Process Inspection (`KERN_PROCARGS2`) & Pre-Move Re-Check:**
   - Initial `proc_name`-only matching missed real `npm` and `brew` processes. Empirical probes on this Mac showed:

     | Real command | `proc_name` | `proc_pidpath` | `KERN_PROCARGS2` (`argv`) |
     |---|---|---|---|
     | `npm install --offline --no-audit --no-fund` | `node` | `.../bin/node` | `["npm install", "", ...]` |
     | `npm exec -- node -e ...` | `node` | `.../bin/node` | `["npm exec node -e", ...]` |
     | `brew config` (bash wrapper) | `bash` | `/bin/bash` | `["/bin/bash", "-p", "/opt/homebrew/Library/Homebrew/brew.sh", "config"]` |
     | `brew ruby -e 'sleep 3'` | `ruby` | `/opt/homebrew/Library/Homebrew/vendor/portable-ruby/4.0.10/bin/ruby` | `[portable-ruby, ..., "-I", ".../Library/Homebrew", ...]` |

   - Added `RunningProcessDescriptor` (`parseProcArgs2(_:)` + `inspect(pid:)`) reading `proc_name`, `proc_pidpath`, and `sysctl(KERN_PROCARGS2)` for live PIDs.
   - Verified with a **real-process unit test** (`testRealRunningNpmBrewAndUnrelatedNodeProcesses`): detects live offline `npm install` (`"npm"`) and live `brew ruby` (`"brew"`) while **not** blocking a live unrelated `node -e` process.
   - **Reliability caveat:** Argument inspection is still best-effort (very short-lived commands, unusual wrappers, or unreadable `KERN_PROCARGS2` can be missed). Added `DeveloperCacheCopy.closeToolsWarning` to the confirmation dialog: *"Close Xcode, npm, and Homebrew before continuing. Automatic detection inspects process arguments and may miss very short-lived or wrapped commands."*

3. **Process-Safe Trash Service (`ORBIT/Services/DiskService/DeveloperCacheService.swift`):**
   - Reads real custom-location overrides (`HOMEBREW_CACHE`, `npm_config_cache` / `NPM_CONFIG_CACHE`, `com.apple.dt.Xcode` `IDECustomDerivedDataLocation`).
   - Runs scans inside `Task.detached(priority: .utility)` with cancellation support.
   - Re-checks running tools AND root status immediately before Trash; re-validates every item via `isSafeDirectChildToTrash`; calls `FileManager.default.trashItem(at:resultingItemURL:)` **only** (never `removeItem`, never empties Trash); reports moved vs failed items separately.

4. **UI & State (`ORBIT/Features/DiskAnalyzer/DeveloperCachesSection.swift`, `DiskAnalyzerView.swift`, `OrbitAppModel.swift`):**
   - Expandable cards inside **Storage** (auto-scans once on `.onAppear`, plus **Scan Caches** / **Rescan** / **Cancel**), default **nothing selected**, per-cache **Select all** / **Clear selection**, confirmation dialog listing item names (up to 20 inline + overflow) + total size + honest Trash wording + close-tools warning, **Running** and **Unsupported** badges, and read-only **Docker Disk Usage** card (`docker system df` main command + `docker system prune` under an explicit permanent-deletion warning).
   - Fixed `OrbitFormat.diskBytes(0)` in `ORBIT/Core/Formatting/OrbitFormat.swift` to return `"0 KB"` instead of `ByteCountFormatter`'s `"Zero KB"`.

---

## 2. Follow-Up Fixes Completed in This Phase

1. **Dock & `⌘ Tab` Activation Policy (`ORBIT/App/OrbitApp.swift`):**
   - When the last primary Orbit window closes (`⌘W` or red close button), `OrbitWindowCoordinator` checks live window visibility on the next `@MainActor` turn and switches `NSApp.setActivationPolicy(.accessory)`, removing Orbit from the Dock and `⌘ Tab` while keeping the menu bar item, global hotkeys, and Quick-Paste alive.
   - Reopening via **Open Orbit**, `⌘O`, `⌘,`, or Dock reopen restores `.regular` **only** if `showInDock` is `true` (never shows the Dock icon if the user turned it off), then orders front and activates.
   - `applicationShouldTerminateAfterLastWindowClosed` remains `false`, so `⌘Q` still quits completely.
   - Set `window.delegate = self` on `onboardingWindow` as well.

2. **Menu Bar Click Routing — Root Cause & Fix (`ORBIT/App/MenuBarStatusController.swift`):**
   - **Root cause (proven by temporary `/tmp/orbit-menubar-debug.log`):** On macOS 26/27 out-of-process menu bars, every `mouseDown` event delivered `event.locationInWindow = (102.0, 19.0)` (exact center of the `204×38` status-bar window → `viewPt = (94.0, 11.0)`), which always fell inside `memory: {{62.5, 0}, {56.5, 22}}`.
   - **Fix:** Added `viewPoint(for:)` converting global `NSEvent.mouseLocation` via `window.convertPoint(fromScreen:)` (verified `NSStatusBarWindow.frame` provides real screen coordinates). Used in `mouseMoved`, `mouseDown`, and `rightMouseDown`.
   - Changed `segmentAt(_:)` to return `nil` on a miss instead of silently falling back to `segments.first`, ignoring misses cleanly.
   - Removed all temporary diagnostic logging from `MenuBarStatusController.swift` and `MenuBarPopoverView.swift`, and deleted `/tmp/orbit-menubar-debug.log`.

3. **Menu Bar Spacing, Fixed-Width Digits & Hide Battery % Setting:**
   - **Root cause of trailing gap after Battery:** `NSStatusBar` itself adds **16 pt** of horizontal padding around the button (`winFrame = 196` vs `item.length = 180`, i.e., `8 pt` left + `8 pt` right), stacked on Orbit's `horizontalOuterPadding = 5` + `segmentInnerPadding = 5` (`+10 pt` per side) plus `2 pt` trailing SF Symbol padding (`padR = 2`).
   - **Fix (`MenuBarStatusController.swift`):** Cached bitmap ink bounds (`padL`, `padR`, `inkWidth`) per SF Symbol so CPU (`inkW=12`), RAM (`inkW=13`), and Battery (`inkW=18`) align by **visible ink** with an identical `3.5 pt` icon-to-number gap. Set `horizontalOuterPadding = 0`, `segmentInnerPadding = 2.5`, equal `segmentGap = 6`, and reserved fixed left-aligned monospaced widths (`"100%"` / `"100.0%"` / `"99.9M"`) so items never shift between 1, 2, and 3 digits.
   - **Hide battery percentage toggle:** Added `showBatteryPercentage: Bool` (default `true`, backward-compatible decode) in `MenuBarConfiguration.swift`, updated `OrbitAppModel.menuBarEntry(for: .battery)` to emit `valueText: ""` when off, and added **Show battery percentage** toggle in `SettingsView.swift` under **Settings → Menu Bar → Visibility & Style**.

4. **Fullscreen Popover & Esc / Click-Outside Dismissal (`MenuBarStatusController.swift`):**
   - Initially setting `window.level = .popUpMenu` and overwriting `collectionBehavior` broke `NSPopover`'s `.transient` dismissal.
   - Fixed by using `window.collectionBehavior.formUnion([.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle])` (preserving AppKit's flags and natural window level).
   - Added explicit dismiss monitors while the popover is shown (always cleaned up in `closePopover()`, `popoverDidClose`, and `tearDown`):
     - Global mouse monitor (`.leftMouseDown`, `.rightMouseDown`) closes when clicking outside both the popover and the Orbit menu bar item.
     - Local mouse monitor closes when clicking inside another Orbit window.
     - Local key monitor closes on **Escape** (`keyCode == 53`) and consumes the event.

---

## 3. Files Changed (Phase 5 + Follow-Ups)

- **[DeveloperCacheModels.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Core/Monitoring/DeveloperCacheModels.swift)** *(new)* — allow-list, `RunningProcessDescriptor` (`KERN_PROCARGS2`), symlink/custom-location detection, safe internal broken-link check, scanner, Docker inspector, copy constants.
- **[DeveloperCacheService.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Services/DiskService/DeveloperCacheService.swift)** *(new)* — live `libproc` + `KERN_PROCARGS2` + `NSWorkspace` checks, detached cancellable scan, `trashItem`-only mover with pre-move re-check.
- **[DeveloperCachesSection.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/DiskAnalyzer/DeveloperCachesSection.swift)** *(new)* — expandable cache cards, collapsed symlink summary line, default-empty selection, confirmation dialog with close-tools warning, read-only Docker card.
- **[DiskAnalyzerView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/DiskAnalyzer/DiskAnalyzerView.swift)** — embeds `DeveloperCachesSection()` and triggers initial scan on appear.
- **[OrbitAppModel.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/App/OrbitAppModel.swift)** — dev-cache state/actions + `showBatteryPercentage` handling in `menuBarEntry(for: .battery)`.
- **[OrbitFormat.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Core/Formatting/OrbitFormat.swift)** — `diskBytes(0)` returns `"0 KB"`.
- **[OrbitApp.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/App/OrbitApp.swift)** — `.accessory` / `.regular` activation policy transitions on window close/reopen respecting `showInDock`.
- **[MenuBarConfiguration.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Core/Configuration/MenuBarConfiguration.swift)** — `showBatteryPercentage` with backward-compatible decoding.
- **[MenuBarStatusController.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/App/MenuBarStatusController.swift)** — real cursor hit-testing (`NSEvent.mouseLocation`), deliberate `nil` miss handling, ink-bound spacing + fixed-width digits, fullscreen `collectionBehavior`, Esc & click-outside dismiss monitors.
- **[SettingsView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Settings/SettingsView.swift)** — **Show battery percentage** toggle in **Settings → Menu Bar → Visibility & Style**.
- **[OrbitPhase5Tests.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/Tests/OrbitCoreTests/OrbitPhase5Tests.swift)** *(new)* — 12 unit tests (using a temporary fake `homeURL`, plus live `node`/`npm install`/`brew` process test).

---

## 4. Automated & Build Verification

- **`swift test`:** **79 / 79 passed** (`0` failures, `2.161s`), including all 12 tests in `OrbitPhase5Tests`:
  - `testBashBrewWrapperDetectedWithoutBlockingPlainBash`
  - `testCleanupCopyAndFailureAccounting`
  - `testCustomLocationOverrideReportsUnsupportedAndBlocksTrash`
  - `testDirectChildrenAllowedForAllThreeRootsOnly`
  - `testDiskBytesFormatsZeroAsZeroKB`
  - `testDockerInspectionIsReadOnlyAndDetectsSymlink`
  - `testMenuBarConfigDecodesLegacyJSONWithBatteryPercentageShown`
  - `testOutsidePathsSystemPrefixesAndDockerRejected`
  - `testRealRunningNpmBrewAndUnrelatedNodeProcesses` (`2.106s`, live `node`, offline `npm install`, `brew ruby`)
  - `testRunningToolMatcherBlocksActiveCachesWithoutNodeFalsePositive`
  - `testSymlinkedDirectChildMarkedUnsupportedAndUnselectable` (internal valid, internal broken, external `nil`)
  - `testSymlinkedRootAndAncestorReportUnsupportedAndBlockTrash`
- **Static safety checks:** Confirmed zero `removeItem`, zero Trash-emptying calls, zero `"freed"` claims in user-facing copy, and zero leftover `orbit-menubar-debug` / `orbitMenuBarDebugLog` references.
- **Release build & install (`zsh Scripts/build-app.sh`):** Latest build succeeded (`27.78s`, zero warnings), signed with `Apple Development: yuvrajkap22@gmail.com (49VX3VVX9N)` (`TeamIdentifier=7ZT864LD8M`, `Identifier=com.orbit.utility`), old `/Applications/ORBIT.app` moved to `~/.Trash/`, installed via `ditto`, verified with `codesign --verify --deep --strict`, launched (`PID 48793`).
- **Live process snapshot (`ps`):** `PID 48793` observed at **`0.0%` CPU**, **`148,896 KB` (~145.4 MB) RSS**. *(Close to the `150 MB` Phase 6 budget — flagged for Phase 6 profiling.)*

---

## 5. What Could Not Be Tested Automatically (Manual Checks Remaining)

`osascript` lacks Assistive Access (`-25211`), so interactive GUI checks must be verified manually on your Mac before approving Phase 5:
1. **Menu bar click routing:** Click **CPU**, **RAM**, and **Battery** with the popover both **closed** and **already open** → confirm each opens its own tab.
2. **Menu bar spacing & stability:** Check equal ink-to-number gap, equal gaps between metrics, reduced gap after Battery, and zero horizontal shift across 1/2/3 digits.
3. **Hide battery percentage:** Toggle **Show battery percentage** off/on in **Settings → Menu Bar** → confirm icon-only Battery still clicks through to the Battery tab.
4. **Fullscreen & dismissal:** Press **Esc** and click outside (Desktop, another app, Orbit main window) to confirm immediate close on both Desktop and inside a **fullscreen app**.
5. **Dock policy:** Close main window (`⌘W` / red button) → leaves Dock & `⌘ Tab`, hotkeys/Quick-Paste/menu bar keep working; **Open Orbit** restores it (unless **Show icon in Dock** is off); `⌘Q` quits completely.
6. **Developer Caches (`Storage → Developer Caches`):**
   - Confirm Homebrew shows `"No removable items found in this cache."` + `"91 Homebrew shortcuts (not removable here · 91 broken)"`.
   - Test selecting items, confirmation dialog listing items + total size + close-tools warning, Trash result (`"Moved to Trash. Empty Trash to reclaim space."`), and confirming Trash stays unemptied.
   - Verify Docker card (`docker system df`, `docker system prune` warning, copy buttons, no checkbox/Trash button) in Light & Dark modes.

---

## 6. Open Risks / Notes

- **RSS near Phase 6 target:** Current live `PID 48793` RSS is ~`145.4 MB` vs Phase 6 target `< 150 MB` — to be profiled during Phase 6's 1-hour idle soak alongside the earlier `28%` spike check.
- **Process detection is best-effort:** Short-lived commands or unusual wrappers can still escape `KERN_PROCARGS2` inspection (covered by the confirmation-dialog warning).
- **`releaseNotesWindow` delegate:** `UpdateToastController.swift` does not attach `OrbitWindowCoordinator` as its delegate (left untouched per "no other changes").
- **Pre-existing unrelated diff:** `Scripts/build-dmg.sh` retains earlier local edits hiding `.background`/`.fseventsd`.
- **No version bump or release yet:** `Info.plist` is `1.1.11` (Build `11`), `CHANGELOG.md` ends at `v1.1.11`, and `updates.json` is still `v1.1.7`.
