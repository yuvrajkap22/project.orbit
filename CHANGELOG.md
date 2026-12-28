# Changelog

All notable releases for **Orbit** (native Apple Silicon macOS utility).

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
