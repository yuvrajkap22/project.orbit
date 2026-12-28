# Feature Status

| Area | Status | Notes |
|---|---|---|
| Reference archive inspection | Complete | Read-only ZIP preserved unchanged; SHA-256 verified (`a668a166...`) |
| Native `arm64` SwiftUI shell | Complete | Swift 6 / SwiftPM, zero third-party deps, `10 MB` signed `.app` |
| Brand identity (`Orbit Bento`) | Complete | Locked in `Documentation/ORBIT_BRAND_PROMPT.md` & `DESIGN.md` |
| Dual-appearance design system | Complete | Light & Dark tokens (`Colors`, `Typography`, `Themes`, `Icons`, `Components`) |
| CPU aggregate, per-core & thermals | Complete | Mach deltas, `host_processor_info` w/ `vm_deallocate`, leak-free `IOHID` die temps |
| RAM, swap & pressure | Complete | Activity Monitor formula (`App + Wired + Compressed`), `vm.swapusage`, kernel pressure |
| GPU monitoring (Metal / IOKit) | Complete | Public `IOAccelerator` stats + Metal metadata; never fabricates values |
| Process monitor + Energy Impact | Complete | `libproc` + `rusage_info_v4` Activity Monitor-style Energy Impact, cached icons, confirmed quit |
| Persistent local history (SQLite3) | Complete | WAL mode, retention & row cap, powers Overview & Network charts |
| Live customizable menu bar | Complete | Independent `NSStatusItem` widgets, 3-tab popover w/ Energy Impact Top 10 |
| Network monitoring | Complete | `getifaddrs()` + `NWPathMonitor`, wrap/reset-safe rates, session totals, history chart |
| Battery & Power / Keep Awake | Complete | Health %, temp °C, wattage, cycles, Energy Impact card, `IOPMAssertion` timer |
| Advanced Disk Analyzer | Complete | Cancellable, symlink-safe scan, deduplicated `All` view, recoverable Trash cleanup |
| Application & window switching | Complete | Hold/cycle/release overlay, `CGWindowList` + AX + `ScreenCaptureKit` thumbnails, `Settings → Switcher` |
| Global hotkey & `⌘ + Tab` replacement | Complete | Carbon `RegisterEventHotKey` + opt-in AX `CGEventTap` w/ timeout recovery |
| Window Management & Custom Layouts (M6) | Complete | Toggle/settings in `Settings → Switcher`, 13 snap actions, 4 built-in presets, custom CRUD |
| Local Clipboard History (M7) | Complete | Text/RTF/URL/Image (`≤512 KB`), search/pin/favorite/clear/pause, concealed & password-manager exclusions |
| Freemium Entitlements & Licensing (M8) | Complete | Centralized `FeatureRegistry`, `LicenseVerifying` + offline `LocalOnlyLicenseVerifier`, `Settings → License` |
| Performance Benchmark & QA (M9) | Complete | `0.6%` CPU, `127.9 MB` RSS, `47/47` tests passing, clean signed build |
| `ORBIT.dmg` Distribution & Packaging (M10) | Complete (local signing) | `ORBIT.dmg` (`3.9M`) built, signed & checksum-verified; `updates.json` feed wired. Public notarization needs paid Developer ID cert. |
