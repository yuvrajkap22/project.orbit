# Permissions

ORBIT currently requests **no** macOS permissions on launch. CPU, RAM, swap, host diagnostics, and application-mode switching require no special permission.

Settings → Privacy performs **read-only** status checks via `AXIsProcessTrusted()` and `CGPreflightScreenCaptureAccess()` without triggering system prompts.

Future progressive permission requests:

- **Accessibility** — individual window discovery, activation, and window positioning/snapping (Milestones 5 & 6).
- **Screen Recording** — window titles and thumbnails where macOS restricts metadata (Milestone 5).
- **User-selected folder access** — disk analyzer scans outside normally accessible locations (Milestone 4).

ORBIT remains useful when any optional permission is denied. All data and future clipboard history stay local; there is no account, telemetry, or cloud upload by default.
