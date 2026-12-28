# Known Limitations

- The supplied OneMenu ZIP is retained unchanged and read-only at `Reference/OneMenu-26.18.0-Reference.zip`; reference-derived observations are documented in `Documentation/REFERENCE_INSPECTION.md` and no reference code or artwork is reused.
- ORBIT currently has only an ad-hoc development signature. Developer ID signing, hardened runtime review, notarization, DMG artwork/creation, and installation testing remain Milestone 10 work.
- CPU and per-core bars show `Sampling…` briefly on first launch until the second Mach tick snapshot arrives (~300 ms after startup) because utilization is calculated from real deltas, never fabricated.
- `ProcessMonitorService` inspects processes owned by the current user via public `libproc` APIs; root/system daemon task info is intentionally skipped without elevated privileges.
- Per-core bars are labeled `Core 0...N` directly from Mach `host_processor_info`; Apple Silicon P/E-core totals are displayed via `hw.perflevel0/1.physicalcpu` without assuming index-to-cluster mapping.
- GPU metrics depend on public `IOAccelerator` `PerformanceStatistics` keys; if a future Mac or macOS version omits a key, ORBIT displays `Unavailable` rather than fabricating or substituting CPU metrics.
- Individual window mode and optional `⌘ + Tab` replacement (`CGEventTap`) belong to Milestone 5 and require user-granted Accessibility/Screen Recording permissions.
- External dependencies are intentionally zero (native Apple SDK frameworks + system `libsqlite3` only).
- A full visual UI redesign/rebuild pass is scheduled after Milestone 10 once all functional modules are complete.
