# Changelog

All notable releases for **Orbit** (native Apple Silicon macOS utility).

## v1.2.0 — 2026-12-30
First complete free release combining Phases 1–6 (zero accounts, paywalls, or telemetry).
- **Window Switcher (`⌥ Tab`):** Includes Orbit while its main window is open (excluded when closed), adds mouse **hover-to-select** without scroll jumps, and adds **`⌥ Q`** to quit the selected/hovered app (or close window in Windows mode).
- **Onboarding & single-window launch:** Removed the duplicate standalone `"Orbit Settings"` window (`com_apple_SwiftUI_Settings_window`), fixed first-launch Onboarding so it always appears strictly alone until **Let's Go**, and wired Release Notes window close to Dock activation policy.
- **Permissions UX:** Added **Grant Access** buttons in **Settings → Privacy → System Permissions** opening the matching Accessibility or Screen Recording pane directly.
- **Release hardening & verification:** Switched to one consistent self-signed certificate (**`Orbit Code Signing`**) with strict `--release` builds (fails instead of falling back to ad-hoc), generated **`ORBIT.dmg.sha256`** for every DMG, added HTTPS GitHub Releases URL + SHA-256 validation/display in the in-app updater, removed `xattr -cr` in favor of **Privacy & Security → Open Anyway**, and added GitHub Actions CI (`macos-15`).
- **Performance (1-hour idle soak on Apple M2, window & popover closed):** **`0.87%` average CPU**, **`107.55 MB` maximum RSS** (`83 / 83` tests passing).

## v1.1.12 — 2026-12-30
- **Developer Cache Cleanup (`Storage → Developer Caches`):** Added allow-listed cleanup for **Xcode DerivedData**, **npm Cache**, and **Homebrew Cache** (direct children only, default nothing selected, per-cache **Select all**, confirmation dialog listing item names, total size, and a warning to close tools first).
- **Real running-process detection (`KERN_PROCARGS2`):** Inspects executable paths and `argv` alongside `proc_name` / `NSWorkspace` to detect live `npm` (Node rewriting `argv[0]`) and `brew` (bash wrapper + portable Ruby) without falsely blocking unrelated Node/Electron apps, bash scripts, or Ruby scripts; re-checks immediately before Trash.
- **Symlink & custom-location safety:** Flags symlinked/custom cache roots as unsupported instead of `"no caches"`; collapses Homebrew symlinks into one summary line (with safe lexical broken-link count strictly inside the cache root); keeps symlinks unselectable; never deletes permanently or empties Trash (`"Moved to Trash. Empty Trash to reclaim space."`).
- **Read-only Docker card & formatting:** Shows `Docker.raw` size read-only with `docker system df` as the main instruction and `docker system prune` under an explicit permanent-deletion warning. Fixed `OrbitFormat.diskBytes(0)` to show `"0 KB"` instead of `"Zero KB"`.
- **Dock & `⌘ Tab` behavior:** Switches to `.accessory` when the last Orbit window closes (`⌘W` or red button) while keeping the menu bar item, global hotkeys, and Quick-Paste active; restores `.regular` on reopen only when **Show icon in Dock** is on; `⌘Q` still quits completely.
- **Menu bar polish & fixes:** Fixed CPU/RAM/Battery click routing on macOS 26/27 out-of-process menu bars using `NSEvent.mouseLocation` (and removed silent fallback to the first segment on misses); aligned SF Symbols by bitmap ink bounds with equal gaps, reduced trailing space after Battery, and reserved fixed left-aligned monospaced widths for 1/2/3 digits; added **Show battery percentage** toggle in **Settings → Menu Bar**; added fullscreen `collectionBehavior` and explicit **Esc** / outside-click dismissal monitors.

## v1.1.11 — 2026-12-29
- **Quick-Paste Clipboard (`⌃ ⌥ V`):** Non-activating keyable floating overlay with live search, `↑`/`↓` arrow navigation, `Return` to paste/copy, `Esc` to close, pinned-first ordering, empty & encrypted-storage error states (with **Retry**), and Light/Dark support.
- **Safe target capture & Accessibility fallback:** Captures the frontmost app when the shortcut fires; auto-pastes only when Accessibility is granted and the target is a live non-Orbit app (re-verifying focus before posting `⌘ V`); otherwise copies only and keeps the overlay open briefly with a clear message (+ **Open Settings** button if Accessibility is missing).
- **Bidirectional shortcut conflict detection:** Checks Quick-Paste against switcher, all window-snap bindings, and OS `OSStatus`, and checks snap hotkeys back against Quick-Paste.
- **Off-main-thread thumbnail cache:** Decrypts encrypted clipboard image thumbnails off the main thread into a bounded in-memory-only cache (`≤ 60` entries), cleared on delete/eviction and **Clear Everything**.
- **Release Notes fix:** Updated `OrbitReleaseHistory` for `v1.1.11` and ensured `showReleaseNotes()` shows the latest available update's notes when present instead of old `v1.1.7` notes.

## v1.1.10 — 2026-12-29
- **Typography & motion:** Consolidated `OrbitTypography` onto 7 whole-number styles (plus `OrbitIconScale` for SF Symbols), migrated remaining raw text fonts, and routed all animations through `OrbitMotion.resolve(...)` (honoring Reduce Motion and Fast/Regular/Off).
- **Consistent layout & colors:** Added `OrbitPageHeader` across all 8 main pages; unified data colors across Light and Dark modes (CPU lavender `#9AA6FA`/`#5E64D8`, RAM lime `#D2F865`/`#5C7D0A`, Download mint, Upload blue); replaced the 12-pill storage indicator on Overview with a single proportional bar; equalized all 4 Network KPI card heights; fixed `"Nominal"` wrap, `"Memory used"` truncation, and CPU/RAM chart trailing time-label clipping.
- **Charts & accuracy:** Replaced every `.catmullRom` curve with `.monotone`; added bucketed max-preserving downsampling (including **memory peaks** and raw 24 h buckets) with peak bands and dashed peak lines; plotted history charts by real `Date` with segment breaks across gaps; unified Overview and Network peak calculations (`<range> peak · ↓ X/s · ↑ Y/s`) and removed arbitrary network progress limits.
- **Cleanup & accessibility:** Deleted unused `WindowSwitcherView.swift`, removed `Battery Charge Limiter` and `Pro · Soon` layouts badge, fixed `"0 windows indexed"` on Overview launch, added missing VoiceOver labels, and synced `DESIGN.md`, `README.md`, and `FEATURE_STATUS.md`.

## v1.1.9 — 2026-12-29
- **Disk Analyzer:** Recursive large-file discovery (`>= 100 MB`), removed silent `25,000`-entry cap (marks unreadable entries `"at least X"` / `"≥ X"`), included hidden dotfiles, counted package contents in folder sizes without listing internal package files as separate large files, skipped symlinks, added detached throttled scanning with cancellation ID guard, and stopped double-counting `.largeFiles` in totals.
- **Metrics History:** Added `metric_rollups_1m` storing both **averages and peaks** after the 24 h raw window so `7d` and `30d` retention hold real full history; retention pruning and `Clear` now apply to rollups too; unsupported chart range pills are disabled with an explanation.
- **Clipboard History:** Encrypted manifest (`clipboard-history.enc`) and separate image files (`clipboard-images/*.enc`, up to `5 MB`) with `CryptoKit` AES-256-GCM and a local-only Keychain key; safe single-backup migration (`clipboard-history.legacy.json.bak`, auto-deleted on the next successful encrypted launch); corrupt/locked/missing-key failures never overwrite data; `Clear Everything` deletes backups, corrupt copies, and images; quit flush; `1.5 s` excluded-app grace window; `200 MB` total cap keeping pinned items intact.

## v1.1.8 — 2026-12-29
- Fixed window snapping target selection: tracks the last active non-Orbit app via `NSWorkspace.didActivateApplicationNotification` and refuses with a clear message when none exists (no arbitrary fallback).
- Added configurable global Carbon snap hotkeys (`⌃ ⌥ ←`, `⌃ ⌥ →`, `⌃ ⌥ ↑`, `⌃ ⌥ ↓`, `⌃ ⌥ ↩` defaults, plus recordable slots) with conflict detection (`OSStatus`, switcher clash, duplicate clash) and hotkey suspension while recording.
- Fixed multi-monitor layout placement: targets the focused window's display by largest intersection area and only moves windows already on that display.
- Removed first-window AX fallbacks: skips unmatched windows instead of moving an arbitrary window.
- Moved window snapping controls into a dedicated **Settings → Window Snapping** tab, added an inline **Window Snap** drawer to the menu bar popover, and surfaced Accessibility permission prompts + **Open Accessibility Settings** buttons clearly.
- Added a click-through `WindowSnapPreviewOverlay` for single-window snaps and reduced redundant Carbon hotkey churn on focus changes.

## v1.1.7 — 2026-12-29
- Kept **Orbit Free** completely unlocked today and updated **Settings → License** to mark **Orbit Pro** as **Coming soon** (planned as a future one-time upgrade, no forced subscriptions).
- Removed inactive `Verify License` / `Restore Purchases` buttons while payment integration is not yet launched, and changed the saved-layouts badge to **`Pro · Soon`**.
- Updated the in-app **Release Notes** fallback in `UpdateModels.swift` (previously showing `v1.1.5`).
- Added clear first-launch Gatekeeper guidance (**Open Anyway** and `xattr -cr`) in `README.md`.

## v1.1.6 — 2026-12-29
- Added real **Launch at Login** toggle (`SMAppService.mainApp`) inside **Settings → General**, with automatic status sync and guidance if macOS requires approval in Login Items.

## v1.1.5 — 2026-12-29
- Unified **Orbit** display naming and **`Orbit Bento`** styling across app shell, menu bar popover, `⌥ Tab` switcher overlay, onboarding, and controls.
- Added **About This Mac** (`Chipset`, `RAM`, `Software version`, `Storage`, `Battery health`) inside **Settings → About**.
- Removed top-bar **`Open Switcher`** button and Overview `macOS · Apple M2` pill for a calmer dashboard.
- Custom Stitch-matched **`Orbit Bento`** Finder DMG installer artwork.

## v1.1.2 — 2026-12-29
- Added dedicated **`⌥ Tab`** sidebar section (`AltTabView`) with animated **Horizontal Strip**, **Compact Grid**, and **Vertical List** layout preview cards.
- Added **App icons vs. Live thumbnails** toggle, hotkey picker, optional `⌘ + Tab` replacement, default mode, sort order, display placement, Spaces toggle, thumbnail size, item spacing, and excluded apps.
- Removed the `Switch windows ⌥ Tab` button and `⌥ Tab HUD` toggle from the main **Overview** dashboard so it stays focused on CPU, RAM, and system health.
- Updated `updates.json` and in-app Release Notes for **v1.1.2**.

## v1.1 — 2026-12-29
- Added optional local **Battery Notifications** (low threshold `10/15/20/30%` + full charge alert) in **Settings → General**.
- Replaced macOS default pickers with flat **`Orbit Bento` pill dropdowns**.
- Replaced `Configurable Feature Matrix` with **Orbit Pro Benefits** and added offline **Ed25519 license key** docs (`Documentation/LICENSE_KEYS.md`).
- Removed exposed update URL field, removed `Upcoming` tab, and removed top-bar `Open Switcher` CTA.
- Added bounded icon caching (`≤120`), skipped hidden-window app polling, and fixed `Overview` label truncation.

## v0.1.0 — 2026-12-28
- Initial native Apple Silicon (`arm64`) release: CPU/per-core/thermals, Activity Monitor RAM & Energy Impact, GPU, Network, Battery & Keep Awake, Disk Analyzer, Window Management & Custom Layouts, Local Clipboard History, and Menu Bar Popovers.
