#!/bin/zsh
set -euo pipefail

root="${0:A:h:h}"
cd "$root"

release_mode=0
for arg in "$@"; do
  if [[ "$arg" == "--release" ]]; then
    release_mode=1
  fi
done
if [[ "${ORBIT_RELEASE:-0}" == "1" ]]; then
  release_mode=1
fi

# Build & sign the Apple Silicon app bundle first.
if (( release_mode )); then
  zsh Scripts/build-app.sh --release
else
  zsh Scripts/build-app.sh
fi

# Render custom Orbit Bento DMG installer background (from Stitch OrbitDmgInstaller design).
bg="ORBIT/Resources/dmg-background.png"
swift Scripts/render-dmg-bg.swift "$bg"

app=".build/ORBIT.app"
staging=".build/dmg-staging"
rw_dmg=".build/ORBIT-rw.dmg"
dmg="ORBIT.dmg"
vol_name="Orbit"

rm -rf "$staging" "$rw_dmg" "$dmg"
mkdir -p "$staging/.background"

ditto "$app" "$staging/ORBIT.app"
ln -s /Applications "$staging/Applications"
cp "$bg" "$staging/.background/background.png"

# Create writable DMG to lay out Finder window background & icon coordinates cleanly.
hdiutil create \
  -volname "$vol_name" \
  -srcfolder "$staging" \
  -ov \
  -format UDRW \
  "$rw_dmg"

mount_dir="/Volumes/$vol_name"
if [[ -d "$mount_dir" ]]; then
  hdiutil detach "$mount_dir" -quiet || true
fi
hdiutil attach -readwrite -noverify -noautoopen "$rw_dmg" >/dev/null
sleep 1

# Hide internal dot folders (Finder hidden flag + invisible attribute + suppress fsevents logs).
chflags hidden "$mount_dir/.background" 2>/dev/null || true
if [[ -x /usr/bin/SetFile ]]; then
  /usr/bin/SetFile -a V "$mount_dir/.background" 2>/dev/null || true
fi
mkdir -p "$mount_dir/.fseventsd"
touch "$mount_dir/.fseventsd/no_log"
chflags hidden "$mount_dir/.fseventsd" 2>/dev/null || true
if [[ -x /usr/bin/SetFile ]]; then
  /usr/bin/SetFile -a V "$mount_dir/.fseventsd" 2>/dev/null || true
fi

# Apply Orbit Bento background & exact icon placement inside Finder (falls back gracefully if unavailable).
# Move dot folders far off-screen too so even users with "Show Hidden Files" (⌘⇧.) never see them overlap artwork.
osascript <<EOF || true
tell application "Finder"
  tell disk "$vol_name"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {260, 180, 940, 620}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 96
    set text size of viewOptions to 12
    set background picture of viewOptions to file ".background:background.png"
    set position of item "ORBIT.app" of container window to {176, 236}
    set position of item "Applications" of container window to {504, 236}
    try
      set position of item ".background" of container window to {1800, 1800}
    end try
    try
      set position of item ".fseventsd" of container window to {1960, 1800}
    end try
    try
      set position of item ".DS_Store" of container window to {2120, 1800}
    end try
    try
      set position of item ".Trashes" of container window to {2280, 1800}
    end try
    close
    open
    update without registering applications
    delay 1
  end tell
end tell
EOF

# Remove any Finder-created .fseventsd log files before final compression.
rm -rf "$mount_dir/.fseventsd"/* 2>/dev/null || true
touch "$mount_dir/.fseventsd/no_log" 2>/dev/null || true
chflags hidden "$mount_dir/.fseventsd" "$mount_dir/.background" 2>/dev/null || true

sync
hdiutil detach "$mount_dir" -quiet || hdiutil detach "$mount_dir" -force -quiet || true
sleep 0.5

# Compress into final read-only distributable ORBIT.dmg.
hdiutil convert "$rw_dmg" -format UDZO -imagekey zlib-level=9 -o "$dmg"
rm -rf "$rw_dmg" "$staging"

# Sign the DMG with the configured self-signed certificate (required in release mode).
find_signing_identity() {
  local target="$1"
  security find-identity -p codesigning 2>/dev/null \
    | sed -n 's/.*"\([^"]*\)".*/\1/p' \
    | grep -Fx "$target" \
    | head -n 1 || true
}

identity="${ORBIT_CODESIGN_IDENTITY:-}"
if (( release_mode )); then
  target_identity="${identity:-Orbit Code Signing}"
  matched="$(find_signing_identity "$target_identity")"
  if [[ -z "$matched" ]]; then
    echo "ERROR: Release DMG requires signing certificate \"$target_identity\" in Keychain." >&2
    exit 1
  fi
  identity="$matched"
else
  if [[ -z "$identity" ]]; then
    identity="$(find_signing_identity "Orbit Code Signing")"
  fi
  if [[ -z "$identity" ]]; then
    identity="$(security find-identity -v -p codesigning 2>/dev/null \
      | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p; s/.*"\(Apple Development:[^"]*\)".*/\1/p' \
      | head -n 1 || true)"
  fi
fi

if [[ -n "$identity" ]]; then
  codesign --force --sign "$identity" "$dmg"
  echo "Signed $dmg with: $identity"
fi

hdiutil verify "$dmg"

size="$(du -sh "$dmg" | awk '{print $1}')"
sha="$(shasum -a 256 "$dmg" | awk '{print $1}')"
echo "${sha}  ${dmg}" > "${dmg}.sha256"
echo "Created $dmg ($size)"
echo "SHA-256 (checks for corrupted or mismatched downloads): $sha"
echo "Wrote ${dmg}.sha256"
