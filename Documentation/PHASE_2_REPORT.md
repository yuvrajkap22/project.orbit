# Orbit Phase 2 (`v1.1.9`) Engineering & Testing Report

**Date:** 2026-12-29  
**Target:** Native Apple Silicon macOS utility (`arm64`, macOS 14+, Swift 6, zero third-party deps)  
**Status:** Implemented, unit-tested (`61 / 61` passing, `0` failures, `0` warnings). No release published; `updates.json` untouched.

---

## 1. What Was Fixed

### A. Disk Analyzer (Accuracy, Package Handling & Cancellation Safety)
- **Recursive large-file discovery (`>= 100 MB`):** Extracted pure, testable `DiskScannerCore` in `ORBIT/Core/Monitoring/DiskScannerCore.swift`. Walks nested directories recursively and deduplicates discovered large files by path.
- **No silent `25,000`-entry cap:** Removed `visitCap = 25_000`. Marks `isPartialSize` / `isPartial = true` only when an entry cannot be read, and UI displays `"≥ X"` / `"at least X"`.
- **Hidden files included:** Removed `.skipsHiddenFiles` so dotfiles (`.git`, `.cache`, `.npm`, `.venv`) count toward folder sizes.
- **Package handling:** Package contents (e.g., `.photoslibrary`, `.app`, `.framework`) are **counted in folder sizes**, while files inside packages are **never** listed as separate large files.
- **Symlink safety:** Continues skipping symlinks (`isSymbolicLink == true`) without following loops or deleting symlinks.
- **Off-main-thread + throttled + stale-progress guard:** Runs inside `Task.detached(priority: .utility)` with `~120 ms` progress throttling, cooperative cancellation, and a monotonic `activeDiskScanID` in `OrbitAppModel` so cancelled/superseded scans never overwrite UI state.
- **No double-counting:** Added `DiskScanResult.uniqueTotalBytes` summing primary categories excluding `.largeFiles`.

### B. Metrics History (Raw 24 h + 1-Minute Averages & Peaks)
- **Table `metric_rollups_1m` added** in `ORBIT/Core/Persistence/MetricsHistoryStore.swift`:
  - Raw `metric_samples` kept for **24 hours** (cap `45,000` rows).
  - Older samples inside `7d` / `30d` retention roll up into `metric_rollups_1m` storing **both average AND peak** (`cpu_total_avg`, `cpu_total_peak`, `mem_used_avg`, `mem_used_peak`, `swap_used_avg`, `swap_used_peak`, `pressure_peak`, `gpu_util_avg`, `gpu_util_peak`, `net_down_avg`, `net_down_peak`, `net_up_avg`, `net_up_peak`, `disk_used_avg`, `disk_used_peak`).
  - `7 days`: `<= 43,200` raw + `<= 8,640` rollup rows (real full 7 days, no truncation to 2.8 days).
  - `30 days`: `<= 43,200` raw + `<= 41,760` rollup rows (real full 30 days, no truncation to 5.8 days).
- **Retention & Clear apply to rollups:** `prune(now:)` deletes expired rows from `metric_rollups_1m` (and empties it when retention shrinks to `<= 24h`). `clear()` deletes both `metric_samples` and `metric_rollups_1m`.
- **Chart range gating:** Added `HistoryRange.isSupported(by:)`. `NetworkView` disables ranges longer than `historyRetention` with an explanation pointing to **Settings → Monitoring**, and `OrbitAppModel.updateHistoryRetention` auto-clamps `selectedHistoryRange` if retention shrinks.

### C. Clipboard History (CryptoKit AES-256-GCM, Safe Migration & Failure Handling)
- **Injectable core engine:** Added `ClipboardStorageEngine`, `ClipboardCryptoBox` (`ORBE1` header + AES-256-GCM), and `ClipboardKeyStoring` protocol in `ORBIT/Core/Monitoring/ClipboardStorageEngine.swift`.
- **Keychain key store:** Added `ClipboardKeychainStore` in `ORBIT/Services/ClipboardService/ClipboardKeychainStore.swift` (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, `kSecAttrSynchronizable = false`, service `"com.orbit.utility.clipboard"`).
- **One plaintext migration backup + auto-delete:**
  - Copies `clipboard-history.json` → `clipboard-history.legacy.json.bak` (`0600`).
  - Extracts inline images (`<= 5 MB`) into separate encrypted files (`clipboard-images/<uuid>.enc`).
  - Encrypts manifest → `clipboard-history.enc` (`0600`), verifies decrypt + item count round-trip, and removes `clipboard-history.json` so **only one** plaintext backup remains.
  - On a **later launch** where `clipboard-history.enc` loads and decrypts cleanly, permanently deletes `clipboard-history.legacy.json.bak` (approved exception to Trash rule) and surfaces a notice to the user.
- **Failure safety (zero silent wipes, zero plaintext fallback):**
  - Locked/denied Keychain during launch or migration: leaves existing files untouched, enters read-only/paused-persistence mode, shows notice + **Retry** button.
  - Missing Keychain key over existing `clipboard-history.enc`: refuses to mint a replacement key or overwrite existing encrypted data.
  - Corrupt ciphertext / unreadable file: copies to timestamped `clipboard-history.<stamp>.corrupt.enc.bak` (`0600`) and pauses persistence instead of overwriting with `[]`.
- **Clear Everything (`keepPinned: false`):** Deletes `clipboard-history.enc`, `clipboard-history.json`, ALL `clipboard-history.*.bak` backups/corrupt copies, and the entire `clipboard-images/` directory.
- **Quit flush:** `ClipboardMonitorService.tearDown()` now calls `flushPendingSave()` synchronously instead of cancelling `saveTask`.
- **1.5 s excluded-app grace window:** Observes `NSWorkspace.didActivateApplicationNotification`, skips capture if an excluded app (password manager) was active within `1.5 s`, and keeps `containsConcealedType`.
- **5 MB image limit + 200 MB total cap (pinned never evicted):** Raises image limit from `512 KB` to `5 MB`, stores images separately as encrypted files, counts pinned items toward the `200 MB` cap while never evicting them, and displays `lastSkippedReason` if an item is skipped.

---

## 2. Files Changed

- **[DiskModels.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Core/Monitoring/DiskModels.swift)** — `isPartialSize`, `isPartial`, `uniqueTotalBytes`.
- **[DiskScannerCore.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Core/Monitoring/DiskScannerCore.swift)** *(new)* — pure recursive scanner with hidden files, symlink safety, and package boundary handling.
- **[DiskAnalyzerService.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Services/DiskService/DiskAnalyzerService.swift)** — detached execution, throttled progress, cancellation check, delegates to `DiskScannerCore`.
- **[DiskAnalyzerView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/DiskAnalyzer/DiskAnalyzerView.swift)** — uses `uniqueTotalBytes` and displays `"at least X"` / `"≥ X"` for partial sizes.
- **[MetricsHistoryStore.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Core/Persistence/MetricsHistoryStore.swift)** — `metric_rollups_1m` (average + peak), retention & clear on rollups, `HistoryRange.isSupported(by:)`.
- **[NetworkView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Network/NetworkView.swift)** — disables unsupported chart ranges with explanation.
- **[ClipboardModels.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Core/Monitoring/ClipboardModels.swift)** — `imageFileName`, `imageByteCount`, `withoutInlineImageData()`, `enforceStorageCap(...)`, `isWithinExcludedGraceWindow(...)`.
- **[ClipboardStorageEngine.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Core/Monitoring/ClipboardStorageEngine.swift)** *(new)* — `ClipboardKeyStoring`, `ClipboardCryptoBox`, single-backup migration, next-launch cleanup, corrupt backups, `clearAllData()`.
- **[ClipboardKeychainStore.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Services/ClipboardService/ClipboardKeychainStore.swift)** *(new)* — Security.framework local-only Keychain store.
- **[ClipboardMonitorService.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Services/ClipboardService/ClipboardMonitorService.swift)** — wires engine, 1.5 s grace window, 5 MB / 200 MB cap, quit flush, skip/storage notices.
- **[ClipboardView.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/Features/Clipboard/ClipboardView.swift)** — notice/retry banner, skipped-item banner, lazy encrypted image loading, clear confirmation text.
- **[OrbitAppModel.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/ORBIT/App/OrbitAppModel.swift)** — `activeDiskScanID` guard and `selectedHistoryRange` clamping when retention shrinks.
- **[OrbitPhase2Tests.swift](file:///Users/yuvrajkapoor/Documents/GitHub/project.orbit/Tests/OrbitCoreTests/OrbitPhase2Tests.swift)** *(new)* — 9 unit tests.

---

## 3. Automated Verification

- **`swift build`:** succeeded in `18.03s` (zero errors, zero warnings).
- **`swift test`:** **61 / 61 passed** (`0` failures, `0.030s`), including **9 new tests** in `OrbitPhase2Tests`:
  - `testDiskScannerIncludesHiddenFilesFindsNestedLargeFilesAndSkipsSymlinks`
  - `testDiskScannerCountsPackageSizeButExcludesPackageChildrenFromLargeFiles`
  - `testDiskScanResultUniqueTotalBytesExcludesLargeFiles`
  - `testHistoryRollupsPreserveAveragesPeaksRetentionAndClear`
  - `testHistoryRangeSupportedByRetentionPolicy`
  - `testClipboardCryptoBoxRoundTripAndTamperRejection`
  - `testLegacyMigrationCreatesSingleBackupThenDeletesItOnLaterLaunch`
  - `testKeychainFailureAndMissingKeyAndCorruptFileNeverOverwriteData`
  - `testClipboardStorageCapNeverEvictsPinnedItemsAndGraceWindow`

---

## 4. Manual Test Steps: Upgrade from `1.1.8` → Build 1 → Build 2 (Keychain Access)

1. **Seed real plaintext history (on `1.1.8`):**
   - Copy 2–3 text strings, 1 URL, and 1 small image (< 512 KB) in `1.1.8`. Pin one item. Quit Orbit (`⌘ Q`).
   - Confirm `~/Library/Application Support/ORBIT/clipboard-history.json` exists.
2. **Install Build 1 (Phase 2) over `1.1.8`:**
   - Run `zsh Scripts/build-app.sh` and copy `.build/ORBIT.app` to `/Applications/ORBIT.app`.
   - Launch Orbit, open **Clipboard**:
     - Verify all text, URL, image, and pinned state are intact.
     - Confirm banner says temporary plaintext backup will be removed on the next launch.
     - In Terminal: `ls -la ~/Library/Application\ Support/ORBIT/` → verify `clipboard-history.enc`, `clipboard-images/*.enc`, **one** `clipboard-history.legacy.json.bak` (`-rw-------`), and **no** `clipboard-history.json`.
3. **Second launch (auto-delete plaintext backup):**
   - Quit (`⌘ Q`) and relaunch Orbit.
   - Verify banner says the temporary plaintext migration backup was removed.
   - Confirm `clipboard-history.legacy.json.bak` is gone and all items + image still display and copy cleanly.
4. **Install Build 2 over Build 1 (verify Keychain persistence across rebuilds):**
   - Run `zsh Scripts/build-app.sh` again (signed with the same `Apple Development` cert — note: ad-hoc signing changes CDHash and **will** break Keychain ACL continuity!).
   - Replace `/Applications/ORBIT.app` and relaunch.
   - Verify **no Keychain prompt loop** and all encrypted text + image items still decrypt and copy cleanly.
5. **Clear Everything check:**
   - Click **Clear → Clear Everything (Including Pinned)**.
   - Verify `ls -la ~/Library/Application\ Support/ORBIT/` shows no `clipboard-history.enc`, no `.bak` files, and no `clipboard-images/` folder.
6. **Disk & History quick checks:**
   - Run a Disk Scan and confirm large nested files appear, dotfiles count in folder sizes, `.photoslibrary` internals aren't listed as separate large files, and cancelling mid-scan leaves no stale progress.
   - In **Settings → Monitoring**, switch retention to **1 hour** and open **Network** → verify **24h** and **7d** pills are disabled with an explanation.

---

## 5. Open Risks & Phase 3 Handoff

- **Signing identity matters for Keychain continuity:** Rebuilding with **ad-hoc** signing (`codesign --sign -`) changes the binary CDHash and can cause macOS Keychain to prompt or deny access to the existing key. Rebuilds must use the same `Apple Development` / `Developer ID` certificate.
- **UI typography/header polish deferred to Phase 3 (`v1.1.10`):** The new banners in `ClipboardView` and range note in `NetworkView` follow existing local styles; Phase 3 will unify all text styles via `OrbitTypography` and harmonize light/dark headers, charts, and accessibility labels.
- **Peak rollup visualization:** `HistorySample` now preserves `cpuTotalPeak`, `gpuUtilizationPeak`, `networkDownPeakBps`, and `networkUpPeakBps` from `metric_rollups_1m`. Chart rendering of peak bands/tooltips can be added cleanly during Phase 3 if desired.
- **Unverified on real hardware:** Physical Keychain rebuild test (Section 4), large real-world disk scan timing on `~/Downloads` + `~/Library/Caches`, and 1.5 s password-manager switch timing.
