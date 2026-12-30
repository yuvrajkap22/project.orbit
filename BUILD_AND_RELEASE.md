# Build & Release Guide

Orbit is built natively for **Apple Silicon (`arm64`)** with Swift 6 / SwiftPM and zero third-party dependencies.

## 1. Release Signing Certificate (Self-Signed)

Orbit uses one consistent self-signed code-signing certificate named **`Orbit Code Signing`** (RSA 2048, valid 10 years, Extended Key Usage: **Code Signing**) in your login Keychain. No paid Apple Developer account, Developer ID, notarization, or stapling is used for free releases.

- Back up the exported `.p12` privately **outside** this repository.
- Override the certificate name if needed via `ORBIT_CODESIGN_IDENTITY`.
- Both scripts search `security find-identity -p codesigning` **without** `-v` so self-signed certificates are found even when macOS reports `CSSMERR_TP_NOT_TRUSTED`.

### Switching Certificates — Keychain & Accessibility Impact
Switching from an `Apple Development` certificate to `Orbit Code Signing` changes the app's designated requirement once:
- **Accessibility & Screen Recording (TCC):** You will need to re-grant these once in **System Settings → Privacy & Security** (remove any stuck old entry with `−` if needed). Future builds signed with the **same** `Orbit Code Signing` certificate keep permissions intact.
- **Keychain (Encrypted Clipboard key):** macOS may prompt once on first launch after switching certificates.

## 2. Build & Sign `.app`

```zsh
# Local dev build (prefers Orbit Code Signing, then Apple Development, falls back to ad-hoc)
zsh Scripts/build-app.sh

# Release build (REQUIRES Orbit Code Signing / ORBIT_CODESIGN_IDENTITY; fails instead of ad-hoc)
zsh Scripts/build-app.sh --release
```

Outputs `.build/ORBIT.app` (`arm64`, Hardened Runtime enabled, verified with `codesign --verify --deep --strict`).

## 3. Package Distributable `ORBIT.dmg` + SHA-256

```zsh
zsh Scripts/build-dmg.sh --release
```

Creates, signs, and verifies `ORBIT.dmg` at the repo root (containing `ORBIT.app` and an `Applications` symlink) and writes **`ORBIT.dmg.sha256`** next to it.

The SHA-256 checksum checks for **corrupted or mismatched downloads**. Because both files come from GitHub, it does not independently prove the app is safe.

## 4. First-Launch Instructions for Users

Because Orbit is self-signed (not Apple-notarized):
1. Open `ORBIT.dmg` and drag **ORBIT.app** into **Applications**.
2. Try to open **Orbit** and click **Done** on the warning *(not Move to Trash)*.
3. Open **System Settings → Privacy & Security**, scroll to **Security**, click **Open Anyway**, authenticate, and click **Open**.

## 5. Publishing Updates (`updates.json`)

Orbit checks `https://raw.githubusercontent.com/yuvrajkap22/project.orbit/main/updates.json` (`ORBITUpdateFeedURL` in `ORBIT/Resources/Info.plist`), validates HTTPS download URLs strictly under `https://github.com/yuvrajkap22/project.orbit/releases/`, and displays the optional `sha256` digest in the Release Notes window.

To ship an update:
1. Bump `CFBundleShortVersionString` & `CFBundleVersion` in `ORBIT/Resources/Info.plist`.
2. Run `zsh Scripts/build-dmg.sh --release`.
3. Upload `ORBIT.dmg` and `ORBIT.dmg.sha256` to a new GitHub Release on `yuvrajkap22/project.orbit`.
4. Update `version`, `headline`, `releaseNotes`, `publishedAt`, `downloadURL`, and `sha256` in `updates.json` and push to `main`.
