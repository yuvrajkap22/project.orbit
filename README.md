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
- **Organize windows without bloat:** Toggle Window Snapping inside **Settings → Window Snapping** (or the menu bar popover **Window Snap** drawer), use global Carbon shortcuts (`⌃ ⌥ ←/→/↑/↓/↩` defaults), and apply screen-aware preset or custom layouts.
- **Keep your clipboard searchable & encrypted:** Local-only AES-256-GCM encrypted history (Keychain key) for text, rich text, URLs, and images (`≤5 MB` separate encrypted files, `200 MB` cap keeping pinned items), with a `1.5 s` excluded-app grace window, concealed-type checks, and quit flush.
- **Analyze storage & power safely:** Cancellable, symlink-safe recursive Disk Analyzer (includes dotfiles, counts package sizes without listing package internals as large files) with recoverable Move to Trash cleanup, plus battery health, cycles, wattage, temperature, and `IOPMAssertion` Keep Awake.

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

> **First launch (not Apple-notarized):** Orbit is signed with a consistent self-signed certificate (`Orbit Code Signing`), so macOS Gatekeeper will warn on first launch:
> 1. Try to open **Orbit** from **Applications**.
> 2. When macOS blocks it, click **Done** *(do not click Move to Trash)*.
> 3. Open **System Settings → Privacy & Security**, scroll to **Security**, click **Open Anyway**, authenticate, and click **Open**.
>
> **Verify download integrity (optional):** Each release includes an `ORBIT.dmg.sha256` file. Comparing checksums checks for corrupted or mismatched downloads *(it does not independently prove safety, since both files come from GitHub)*:
> ```zsh
> shasum -a 256 ~/Downloads/ORBIT.dmg
> ```
> See [BUILD_AND_RELEASE.md](BUILD_AND_RELEASE.md) for release signing details.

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
| 1-hr Idle Avg CPU (M2, 2s polling) | `0.87%` |
| 1-hr Max Resident Memory (`RSS`) | `107.55 MB` |
| App / DMG Size | `10 MB` / `4.1 MB` |
| Automated Tests | `83 / 83` passing |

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
