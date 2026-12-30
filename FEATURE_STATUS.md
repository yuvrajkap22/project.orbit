# Feature Status (`v1.1.10` / Free Release Track)

| Area | Status | Notes |
|---|---|---|
| Reference archive inspection | Complete | Read-only ZIP preserved unchanged; SHA-256 verified (`a668a166...`) |
| Native `arm64` SwiftUI shell | Complete | Swift 6 / SwiftPM, zero third-party deps, `10 MB` signed `.app` |
| Brand identity (`Orbit Bento`) | Complete | Locked in `Documentation/ORBIT_BRAND_PROMPT.md` & `DESIGN.md` |
| Dual-appearance design system | Complete | 7 whole-number `OrbitTypography` styles, `OrbitIconScale`, `OrbitPageHeader`, `OrbitMotion.resolve`, readable Light/Dark data colors (CPU lavender, RAM lime, Download mint, Upload blue) |
| CPU aggregate, per-core & thermals | Complete | Mach deltas, `host_processor_info` w/ `vm_deallocate`, leak-free `IOHID` die temps |
| RAM, swap & pressure | Complete | Activity Monitor formula (`App + Wired + Compressed`), `vm.swapusage`, kernel pressure |
| GPU monitoring (Metal / IOKit) | Complete | Public `IOAccelerator` stats + Metal metadata; never fabricates values |
| Process monitor + Energy Impact | Complete | `libproc` + `rusage_info_v4` Activity Monitor-style Energy Impact, cached icons, confirmed quit |
| Persistent local history (SQLite3) | Complete | WAL mode, 24 h raw + `metric_rollups_1m` (avg + peak incl. memory peaks), retention/clear on rollups, max-preserving downsampling, range gating |
| Live customizable menu bar | Complete | Independent `NSStatusItem` segments, toggle-gated popover tabs, inline **Window Snap** & **Clipboard** drawers, Top 10 processes |
| Network monitoring | Complete | `getifaddrs()` + `NWPathMonitor`, session-peak scaling (no arbitrary limits), `.monotone` charts w/ peak bands, time ticks & `/s` units |
| Battery & Power / Keep Awake | Complete | Health %, temp °C, wattage, cycles, Energy Impact card, `IOPMAssertion` timer |
| Advanced Disk Analyzer | Complete | Detached recursive scan, hidden dotfiles included, package sizes counted (internals excluded from large files), no silent `25,000` cap, symlink-safe, `uniqueTotalBytes`, Trash cleanup |
| Application & window switching | Complete | Hold/cycle/release overlay, `CGWindowList` + AX + `ScreenCaptureKit` thumbnails, dedicated **⌥ Tab** section (legacy `WindowSwitcherView.swift` deleted) |
| Global hotkey & `⌘ + Tab` replacement | Complete | Carbon `RegisterEventHotKey` + opt-in AX `CGEventTap` w/ timeout recovery |
| Window Snapping & Layouts (Phase 1) | Complete | Dedicated **Settings → Window Snapping** tab, last-active-app tracking, global `⌃ ⌥` hotkeys + conflict checks + recorder suspension, multi-monitor isolation, strict AX matching, `WindowSnapPreviewOverlay` |
| Encrypted Clipboard History (Phase 2) | Complete | AES-256-GCM via `CryptoKit` + local-only Keychain key, single-backup safe migration (auto-deleted next launch), corrupt/locked/missing-key safeguards, quit flush, `1.5 s` excluded-app grace window, `5 MB` separate encrypted images, `200 MB` cap keeping pinned items |
| Freemium Entitlements (Free for v1.2) | Complete | Centralized `FeatureRegistry` & `LicenseService` preserved; Orbit is 100% free today with Pro marked **Coming soon** (no `Battery Charge Limiter`, no `Pro · Soon` layouts badge) |
| Automated Test Suite | Complete | `83 / 83` passing (`0` failures) |
| `ORBIT.dmg` Distribution & Packaging | Complete (local signing) | Signed w/ `Apple Development` cert & checksum-verified. Public notarization needs paid Developer ID cert (Phase 6). |
