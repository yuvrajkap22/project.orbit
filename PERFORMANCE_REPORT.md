# Performance Report

Measured directly on **Apple M2 (8 cores: 4P + 4E, 16 GB RAM)** running **macOS 27.3**, using `/Applications/ORBIT.app` (`arm64` production build, signed with `Apple Development`).

## Baseline Measurements (Live Active App)

| Metric | Measured Value | Notes |
|---|---|---|
| CPU utilization (active 2s sampling) | **0.6%** | Single shared `SystemMetricsCollector` actor |
| Resident memory (`RSS`) | **127.9 MB** (`0.8%` of 16 GB) | Main window + menu bar popover host + clipboard monitor |
| App bundle size | **10 MB** | Native `arm64` binary + `AppIcon.icns` + `Resources` |
| Unit test suite (`swift test`) | **47 / 47 passed** in **0.017s** | Zero third-party SwiftPM dependencies |

## Efficiency Architecture

- **Zero duplicate polling:** One actor-owned 2-second snapshot feeds Overview, System Monitor, Network, Battery, and the Menu Bar.
- **Process icon caching:** `ProcessActionService` caches `NSImage` icons by `pid` and prunes exited PIDs on every process scan.
- **CoreFoundation safety:** `ThermalMetricsService` uses `Unmanaged<...>?` + `.takeRetainedValue()`, reuses a single `IOHIDEventSystemClient`, and closes `dlopen` in `deinit` (fixing the earlier ~40 CF objects/sec leak).
- **Bounded local persistence:** SQLite3 WAL store enforces retention & row caps; Clipboard JSON store caps images at `≤512 KB` PNG and enforces item count & retention policies.
- **Zero idle background blur / animation loops:** `Orbit Bento` uses flat `#FFFFFF` / `#F5F6FA` surfaces with `1px` hairlines (`Documentation/ORBIT_BRAND_PROMPT.md`).

## Pending Release Benchmarks (Milestone 10 / Multi-Hardware)

- Multi-hour soak test (RSS drift over 4h+ continuous background operation).
- Verification on additional Apple Silicon families (M1 / M3 / M4).
- External multi-display + Spaces switching latency profiling.
