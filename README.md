<div align="center">
  <img src="Documentation/assets/orbit-icon.png" alt="Orbit App Icon" width="96" height="96" />
  <h1>Orbit</h1>
  <p><strong>A lightweight, native macOS system monitor, window switcher, and productivity utility for Apple Silicon.</strong></p>
  <p>Swift 6 · SwiftUI · AppKit · <code>arm64</code> only · Zero third-party dependencies</p>
</div>

---

## What is Orbit?

**Orbit** gives you complete visibility and control over your Mac without becoming another resource-hungry app. Built natively for Apple Silicon (`M1` / `M2` / `M3` / `M4`), it combines live hardware monitoring, Activity Monitor-style Energy Impact, a unified `⌥ + Tab` app/window switcher, window snapping & layouts, storage analysis, and private clipboard history in one `10 MB` app.

---

## How it helps

- **Know what’s slowing or draining your Mac:** Real-time CPU (aggregate & per-core), Apple Silicon die temperatures (`IOHID`), RAM (Activity Monitor formula + pressure & swap), Metal/IOAccelerator GPU, and kernel-backed **Energy Impact** (`rusage_info_v4` CPU + wakeups + disk I/O).
- **Stay light in the menu bar:** Independent, toggleable `NSStatusItem` indicators with a crisp 3-tab popover (`CPU`, `RAM`, `Battery`) and Top 10 processes with inline `Quit` / `Force`.
- **Switch faster:** Hold `⌥ + Tab` (or optional `⌘ + Tab` replacement) to cycle apps or individual windows with live previews, release to switch immediately.
- **Organize windows without bloat:** Enable/disable Window Management right inside **Settings**, snap windows into halves/thirds/corners/center, and apply preset or custom layouts.
- **Keep your clipboard searchable & private:** Local-only text, rich text, URL, and image history (`≤512 KB`) with search, pinning, favorites, retention caps, and automatic password-manager / concealed-type exclusions.
- **Analyze storage & power safely:** Cancellable, symlink-safe Disk Analyzer with recoverable Move to Trash cleanup, plus battery health, cycles, wattage, temperature, adapter telemetry, and `IOPMAssertion` Keep Awake.

---

## Images

<p align="center">
  <img src="Documentation/assets/overview.png" alt="Orbit Overview Dashboard" width="100%" />
</p>

<p align="center">
  <img src="Documentation/assets/network.png" alt="Orbit Network Monitor" width="100%" />
</p>

<p align="center">
  <img src="Documentation/assets/orbit-icon.png" alt="Orbit Icon" width="96" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="Documentation/assets/orbit-mark.svg" alt="Orbit Geometric Mark" width="96" />
</p>

---

## Install

### Option 1 — Download `ORBIT.dmg`
1. Download the latest `ORBIT.dmg` from [GitHub Releases](https://github.com/yuvrajkap22/project.orbit/releases/latest).
2. Open `ORBIT.dmg` and drag **ORBIT.app** into **Applications**.
3. Launch **Orbit**. (On first run, a standalone onboarding walkthrough introduces features and optional permissions.)

> **Note on first launch:** Orbit is currently signed with a local `Apple Development` certificate (not yet Apple-notarized). On first open, either:
> - Click **Done**, open **System Settings → Privacy & Security**, and click **Open Anyway**, **or**
> - Run `xattr -cr /Applications/ORBIT.app` once in Terminal.
>
> For notarized distribution once ready, see [BUILD_AND_RELEASE.md](BUILD_AND_RELEASE.md).

### Option 2 — Build from source
```zsh
git clone https://github.com/yuvrajkap22/project.orbit.git
cd project.orbit
swift test
zsh Scripts/build-dmg.sh
```

This builds `.build/ORBIT.app` (`arm64`), verifies tests, and outputs a signed `ORBIT.dmg` at the repo root.

---

## Requirements & Performance

| Metric | Value |
|---|---|
| Hardware | Apple Silicon (`M1`, `M2`, `M3`, `M4`+) |
| macOS | macOS 14.0+ |
| Active CPU (M2, 2s polling) | `0.6%` |
| Resident Memory (`RSS`) | `127.9 MB` |
| App / DMG Size | `10 MB` / `3.6 MB` |
| Automated Tests | `47 / 47` passing |

---

## Privacy & Permissions

- **No accounts, no cloud, no telemetry.** Everything stays on your Mac.
- **Accessibility** *(optional)* — window raising/closing, window snapping/layouts, and optional `⌘ + Tab` replacement.
- **Screen Recording** *(optional)* — live window thumbnails and titles inside the Window Switcher.
- **Updates** — checks `https://raw.githubusercontent.com/yuvrajkap22/project.orbit/main/updates.json` for new releases inside **Settings → About**.

---

## Documentation

- [ARCHITECTURE.md](ARCHITECTURE.md) — module boundaries & collectors
- [FEATURE_STATUS.md](FEATURE_STATUS.md) — Milestone 1–10 status matrix
- [PERFORMANCE_REPORT.md](PERFORMANCE_REPORT.md) — Apple M2 baseline numbers
- [BUILD_AND_RELEASE.md](BUILD_AND_RELEASE.md) — DMG packaging, notarization & update publishing
- [PERMISSIONS.md](PERMISSIONS.md) — progressive permission details
- [Documentation/ORBIT_BRAND_PROMPT.md](Documentation/ORBIT_BRAND_PROMPT.md) — canonical **Orbit Bento** brand identity
