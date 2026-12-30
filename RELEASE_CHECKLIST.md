# Orbit Release Checklist (Phase 6 / `v1.2.0` Free Release)

Signing model: **one consistent self-signed certificate (`Orbit Code Signing`)** — no Developer ID, no notarization, no stapling.

## Automated & Build Checks
- [x] `swift build` succeeds with zero errors/warnings.
- [x] `swift test` passes (**83 / 83** passed).
- [x] `Scripts/build-app.sh --release` fails cleanly (non-zero exit) when the certificate is missing (never falls back to ad-hoc).
- [x] `Scripts/build-dmg.sh --release` signs `.build/ORBIT.app` and `ORBIT.dmg` with `Orbit Code Signing` and writes `ORBIT.dmg.sha256` (`shasum -a 256 -c ORBIT.dmg.sha256` -> `OK`).
- [x] Public GitHub URLs reachable (`HTTP 200` on repo, `updates.json`, and latest `ORBIT.dmg`).
- [x] `xattr -cr` removed from `README.md` and `BUILD_AND_RELEASE.md`.
- [x] GitHub Actions CI workflow added at `.github/workflows/ci.yml`.
- [ ] Confirm first GitHub Actions CI run passes on `macos-15` after pushing.

## Performance & Idle Soak
- [x] **1-hour idle soak (window & popover closed, `Orbit Code Signing` build):** `1,800` samples every `2 s` via `caffeinate -i zsh -c 'for i in {1..1800}; do ps -o %cpu=,rss= -p $(pgrep -ix orbit); sleep 2; done'`:
  - **Average CPU:** **`0.87%`** (`0.871222%`) — **PASS** (target `< 1%`).
  - **Maximum RSS:** **`107.55 MB`** (`107.547 MB`) — **PASS** (target `< 150 MB`, ~`42 MB` headroom).
- [ ] Confirm first GitHub Actions CI run passes on `macos-15` after pushing.

## Manual Mac Testing (Required Before Tagging `v1.2.0`)
- [ ] **Certificate backup:** Export `Orbit Code Signing` as `.p12` to a secure location outside the repo.
- [ ] **One-time cert switch (`Apple Development` → `Orbit Code Signing`):** Install the new self-signed build over the old app; record whether Keychain prompts once for the encrypted clipboard key and confirm Accessibility & Screen Recording permissions after re-granting once.
- [ ] **Upgrade with data intact (same self-signed cert):** Install a second `Orbit Code Signing` build over the first; verify settings, history, encrypted clipboard, and TCC permissions survive without re-prompting.
- [ ] **Clean install + Gatekeeper:** Download/copy `ORBIT.dmg`, drag to Applications, follow **System Settings → Privacy & Security → Open Anyway**, verify `shasum -a 256` matches `ORBIT.dmg.sha256`.
- [ ] **In-app updater & Release Notes:** Verify `Check for Updates…` fetches `updates.json`, displays release notes + SHA-256 copy box (when `sha256` is present), rejects untrusted URLs, and closing the Release Notes window as the last window switches Orbit to `.accessory`.
- [x] **Window Switcher (`⌥ Tab`):** Manual test passed — Orbit appears when main window is open (excluded when closed), hover-to-select without scroll jump works, and `⌥ Q` quits/closes the selected item.
- [ ] **Appearances:** Check Light mode, Dark mode, and automatic switching.
- [ ] **Dual displays:** Menu bar popover, window snapping, custom layouts, `⌥ Tab`, and Quick-Paste overlay.
- [ ] **Denied permissions:** Verify graceful behavior with Accessibility and Screen Recording denied.
- [ ] **Sleep / wake:** Confirm CPU, memory, network, battery, and hotkeys recover cleanly after sleep/wake.

## Final Release Steps (Only After Sign-Off)
- [ ] Sync `CHANGELOG.md`, `updates.json` (add `sha256` matching `ORBIT.dmg.sha256`), and `README.md`.
- [ ] Upload `ORBIT.dmg` and `ORBIT.dmg.sha256` to GitHub Releases.
- [ ] Tag `v1.2.0`.
