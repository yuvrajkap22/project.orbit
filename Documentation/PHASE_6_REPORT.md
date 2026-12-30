# Orbit Phase 6 Engineering & Release-Readiness Report

**Date:** 2026-12-30  
**Version:** `1.1.12` (Build `12`) — **no release published, `updates.json` unchanged (`v1.1.7`), `v1.2.0` not tagged.**  
**Signing model:** Persistent self-signed certificate **`Orbit Code Signing`** (RSA 2048, valid until 27 December 2036, no personal email/city/state metadata). No Developer ID, notarization, or stapling.

---

## 1. What Was Implemented

1. **Strict Self-Signed Release Scripts (`Scripts/build-app.sh`, `Scripts/build-dmg.sh`):**
   - Verified empirically that `security find-identity -v -p codesigning` **hides** `Orbit Code Signing` (`CSSMERR_TP_NOT_TRUSTED`), whereas `security find-identity -p codesigning` (without `-v`) finds it reliably.
   - Added `--release` mode (`ORBIT_RELEASE=1`) to both scripts:
     - Requires `ORBIT_CODESIGN_IDENTITY` (defaults to **`Orbit Code Signing`**).
     - Searches without `-v` and **exits non-zero** if missing (**never** falls back to ad-hoc signing).
     - Signs `.build/ORBIT.app` with `--force --deep --options runtime --timestamp=none` and verifies with `codesign --verify --deep --strict`.
     - Signs `ORBIT.dmg` with the same identity and writes **`ORBIT.dmg.sha256`**.
     - Non-release (dev) builds remain flexible (prefer `Orbit Code Signing` → `Apple Development` → ad-hoc).
   - Left existing `.background` / `.fseventsd` Finder hiding edits in `Scripts/build-dmg.sh` untouched.

2. **In-App Updater Verification (Option A — Browser Download + SHA-256 Copy):**
   - Verified public reachability (`HTTP 200`):
     - `https://github.com/yuvrajkap22/project.orbit`
     - `https://raw.githubusercontent.com/yuvrajkap22/project.orbit/main/updates.json`
     - `https://github.com/yuvrajkap22/project.orbit/releases/latest/download/ORBIT.dmg`
   - Added `OrbitUpdateValidator` in [UpdateModels.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Core/Configuration/UpdateModels.swift):
     - `isTrustedDownloadURL(_:)`: HTTPS only, host `github.com`, path prefix `/yuvrajkap22/project.orbit/releases/`.
     - `normalizedSHA256(_:)`: accepts exact 64-character hex digests (normalized lowercase); rejects malformed values.
   - Added optional `sha256: String?` to `OrbitUpdateManifest` and `OrbitUpdateNotice.Kind.updateAvailable(downloadURL:sha256:)`.
   - Updated [ReleaseNotesView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Updates/ReleaseNotesView.swift) to display the SHA-256 digest with a **Copy** button when present, labelled honestly: *"SHA-256 checksum (checks for corrupted or mismatched downloads)"*.
   - Updated [OrbitUpdateService.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Services/UpdateService/OrbitUpdateService.swift) and [UpdateToastView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Updates/UpdateToastView.swift).
   - Synced `OrbitReleaseHistory.current(version:)` to `v1.1.12`.

3. **Release Notes Window Dock-Policy Fix:**
   - Updated [UpdateToastController.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Updates/UpdateToastController.swift) to conform to `NSWindowDelegate` and invoke `onReleaseNotesWillClose` when `releaseNotesWindow` closes.
   - Wired `onReleaseNotesWillClose` in [OrbitApp.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/App/OrbitApp.swift) to `coordinator.updateActivationPolicyForWindows()`, so closing the Release Notes window as the last visible window switches Orbit cleanly to `.accessory`.

4. **Documentation & CI:**
   - Removed `xattr -cr` from [README.md](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/README.md) (confirmed zero `xattr` mentions in `README.md` and `BUILD_AND_RELEASE.md`).
   - Added step-by-step **System Settings → Privacy & Security → Open Anyway** first-launch instructions and honest SHA-256 verification notes (corrupted/mismatched downloads only — not proof of safety, since both files come from GitHub).
   - Updated [BUILD_AND_RELEASE.md](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/BUILD_AND_RELEASE.md) for the self-signed `--release` workflow and certificate-switching Keychain/TCC impact.
   - Added [.github/workflows/ci.yml](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/.github/workflows/ci.yml) (`macos-15`, `swift build`, `swift test`, no secrets/certs).
   - Expanded [RELEASE_CHECKLIST.md](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/RELEASE_CHECKLIST.md).
   - Added [OrbitPhase6Tests.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/Tests/OrbitCoreTests/OrbitPhase6Tests.swift) (4 unit tests).

---

## 2. Verification Results

- **`swift build`:** Succeeded (`8.53s`, zero warnings).
- **`swift test`:** **83 / 83 passed** (`0` failures, `2.158s`), including all 4 new `OrbitPhase6Tests`.
- **Missing-certificate guard:** `ORBIT_CODESIGN_IDENTITY="NonExistentCert" zsh Scripts/build-app.sh --release` exited non-zero with:
  `ERROR: Release build requires signing certificate "NonExistentCert" in Keychain (never falls back to ad-hoc).`
- **Release DMG build (`zsh Scripts/build-dmg.sh --release`):**
  - `.build/ORBIT.app`: `arm64`, `Identifier=com.orbit.utility`, **`Authority=Orbit Code Signing`**, `codesign --verify --deep --strict` passed.
  - `ORBIT.dmg`: `4.1M`, **`Authority=Orbit Code Signing`**, `hdiutil verify` returned **`VALID`**.
  - `ORBIT.dmg.sha256`: `2cf2453a32c5f7c98c5224e90e69e03ee3e5a28dded07b3211b9ef9b5c9904ac  ORBIT.dmg` (`shasum -a 256 -c ORBIT.dmg.sha256` -> **`ORBIT.dmg: OK`**).

### Full 1-Hour Idle Soak Result *(PASSED — `Orbit Code Signing` build)*
Ran with Orbit's main window and popover closed (`1,800` samples, every `2 s`, 60 minutes total):
```zsh
caffeinate -i zsh -c 'for i in {1..1800}; do ps -o %cpu=,rss= -p $(pgrep -ix orbit); sleep 2; done' | awk '{c+=$1; if($2>m)m=$2} END {print "avg CPU:", c/NR, "max MB:", m/1024}'
```
- **Average idle CPU:** **`0.871%`** (`< 1%` target — **PASSED**).
- **Maximum RSS:** **`107.547 MB`** (`< 150 MB` target — **PASSED**, ~`42 MB` headroom).

*(Earlier 20 s spot check on `PID 48793` was `0.94%` avg CPU / `98.5–104.2 MB` RSS.)*

---

## 3. What You Must Test Manually Before Tagging `v1.2.0`

1. **Back up `Orbit Code Signing`:** Export it from Keychain Access → `login` → My Certificates as `.p12` to a secure private location outside this repository.
2. **One-time certificate switch test:** Install `.build/ORBIT.app` (signed with `Orbit Code Signing`) over `/Applications/ORBIT.app` (currently signed with `Apple Development`). Check whether macOS prompts once for the encrypted clipboard Keychain key, and re-grant **Accessibility** and **Screen Recording** once if needed.
3. **Same-certificate upgrade test:** Build/install a second `Orbit Code Signing` build over the first and confirm settings, history, encrypted clipboard, and TCC permissions remain intact.
4. **Clean install via `ORBIT.dmg`:** Open `ORBIT.dmg`, drag to Applications, follow **System Settings → Privacy & Security → Open Anyway**, and confirm `shasum -a 256 -c ORBIT.dmg.sha256` reports `OK`.
5. **Release Notes window Dock fix:** Close the main window while Release Notes is open, then close Release Notes → confirm Orbit leaves the Dock and `⌘ Tab`.
6. **Full-duration performance tests:** Run the 10-minute idle CPU average and 1-hour idle RSS soak with the main window and popover closed.
7. **Other checklist items:** Light/Dark/System appearances, dual displays, denied permissions, sleep/wake recovery, and verifying the first GitHub Actions CI run after pushing.

---

## 4. Not Done (Per Your Instructions)
- Did **not** publish a GitHub Release.
- Did **not** modify `updates.json` (still `v1.1.7`).
- Did **not** tag `v1.2.0`.
- Left `CHANGELOG.md:43` historical mention of `xattr -cr` untouched (removed from `README.md` and `BUILD_AND_RELEASE.md`).
