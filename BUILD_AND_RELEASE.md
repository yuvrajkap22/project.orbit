# Build & Release Guide

Orbit is built natively for **Apple Silicon (`arm64`)** with Swift 6 / SwiftPM and zero third-party dependencies.

## 1. Build & Sign `.app`

```zsh
zsh Scripts/build-app.sh
```

Outputs `.build/ORBIT.app`, automatically signed with `Developer ID Application` (or `Apple Development` locally) and Hardened Runtime enabled. Override with `ORBIT_CODESIGN_IDENTITY`.

## 2. Package Distributable `ORBIT.dmg`

```zsh
zsh Scripts/build-dmg.sh
```

Creates, signs, and verifies `ORBIT.dmg` at the repo root containing `ORBIT.app` and an `Applications` symlink.

## 3. Notarize for Public Distribution (Requires Paid Apple Developer ID)

```zsh
xcrun notarytool submit ORBIT.dmg --keychain-profile "AC_PASSWORD" --wait
xcrun stapler staple ORBIT.dmg
spctl --assess --type open --context context:primary-signature --verbose ORBIT.dmg
```

> Note: Local builds are signed with `Apple Development` (verified locally), **not** Apple-notarized yet. Notarization requires a `Developer ID Application` certificate and App Store Connect API/keychain credentials.

## 4. Publishing Live Updates to Every User

Orbit checks `https://raw.githubusercontent.com/yuvrajkap22/project.orbit/main/updates.json` (configured via `ORBITUpdateFeedURL` in `ORBIT/Resources/Info.plist`).

To ship an update to all users:
1. Bump `CFBundleShortVersionString` & `CFBundleVersion` in `ORBIT/Resources/Info.plist`.
2. Run `zsh Scripts/build-dmg.sh`.
3. Upload `ORBIT.dmg` to a new GitHub Release on `yuvrajkap22/project.orbit`.
4. Update `version`, `headline`, `releaseNotes`, `publishedAt`, and `downloadURL` in `updates.json` and push to `main`.
