# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Stack

Native macOS application (Apple Silicon `arm64` exclusively): Swift 6, SwiftUI, AppKit, Swift Charts, SQLite3, CoreGraphics, IOKit, Metal, Network, ScreenCaptureKit, Carbon Hotkeys, and Accessibility APIs. Zero third-party SwiftPM dependencies; distributed as `ORBIT.dmg`.

## Users

Primary users are Apple Silicon Mac power users and developers who want system monitoring, unified application/window switching, window management, clipboard history, battery analytics, network stats, and safe disk analysis in one lightweight native utility without running multiple heavy background tools.

## Product Purpose

Give Mac users complete visibility and control over their machine without becoming another resource-consuming app. Success means accurate live metrics from public macOS APIs, instant keyboard-driven switching, reliable local persistence, low idle CPU/memory overhead, and commercial-grade native macOS craft in both Light and Dark appearances.

## Positioning

Combines unified application + individual window switching, system telemetry (CPU, per-core, Activity Monitor-accurate memory, GPU, processes), network, battery/power, storage analysis, window layouts, and local-only clipboard history inside one native zero-dependency Swift/AppKit utility with configurable Free/Pro entitlements, no mandatory account, and no cloud dependency.

## Operating Context

Runs continuously as a menu-bar and desktop macOS app on Apple Silicon Macs (M1–M4+ families), across single and multiple displays, Spaces, full-screen apps, and sleep/wake cycles.

## Capabilities and Constraints

- **Confirmed scope:** CPU/RAM/GPU/process monitoring with SQLite history, network monitoring, battery/power + Keep Awake, symlink-safe disk analyzer (recoverable Move to Trash), unified app + window switcher (hold modifier + cycle + release to commit, optional Accessibility-gated `⌘+Tab` replacement), window management & custom layouts (Milestone 6), local-only clipboard history (Milestone 7), customizable menu-bar widgets & popover, dual Light/Dark/System themes, and local freemium `FeatureRegistry` (no hardcoded payment provider, account, or fixed pricing).
- **Explicit exclusions:** No Intel support, no Electron/web shell, no mandatory account/cloud/telemetry, no fabricated metrics or fake RAM-clearing, no AI system insights, no standalone app launcher, no external monitor brightness/dimming, and no keyboard cleaning mode.
- **Permission posture:** Progressive, minimal, read-only checks. Core features stay useful when optional Accessibility or Screen Recording permissions are denied.

## Brand Commitments

Working name: **ORBIT**. Original geometric orbital mark usable across menu bar, Dock, app icon, and installer artwork. Local-first, calm, native macOS voice. Reference archive (`OneMenu`) is functional inspiration only; never copy proprietary code, branding, or artwork.

## Evidence on Hand

- Existing Swift/SwiftUI/AppKit codebase under `ORBIT/` and unit tests under `Tests/OrbitCoreTests/`.
- Architecture & status documentation in `README.md`, `ARCHITECTURE.md`, `DEVELOPMENT_PLAN.md`, `FEATURE_STATUS.md`, `KNOWN_LIMITATIONS.md`, `PERMISSIONS.md`, `BUILD_AND_RELEASE.md`, `FREEMIUM_FEATURE_MATRIX.md`, `DESIGN.md`, and `Documentation/DIRECTORY_AUDIT.md`.
- **Absences not to fabricate:** No live payment backend, no finalized commercial pricing, no cloud update server URL, no customer testimonials, and no Developer ID signing/notarization yet.

## Product Principles

- Complete visibility and control without becoming another resource-heavy background app.
- Honesty in every measurement (`…`, `—`, or `N/A` when unavailable; cached memory is never framed as wasted).
- Local-first privacy: zero accounts, zero telemetry by default, zero clipboard uploads.
- Native platform familiarity: system accent for controls, semantic hues strictly for data, real macOS vibrancy, and progressive permissions.
- Genuinely useful Free tier backed by a configurable `FeatureRegistry`.

## Accessibility & Inclusion

Support Light, Dark, and System appearances with WCAG AA contrast, macOS Reduce Motion (plus in-app motion/animation-speed controls), Reduce Transparency fallbacks, full keyboard navigation, and VoiceOver labels/hints on interactive controls and gauges.
