#!/bin/zsh
set -euo pipefail

root="${0:A:h:h}"
cd "$root"

# Build & sign the Apple Silicon app bundle first.
zsh Scripts/build-app.sh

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

# Apply Orbit Bento background & exact icon placement inside Finder (falls back gracefully if unavailable).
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
    close
    open
    update without registering applications
    delay 1
  end tell
end tell
EOF

sync
hdiutil detach "$mount_dir" -quiet || hdiutil detach "$mount_dir" -force -quiet || true
sleep 0.5

# Compress into final read-only distributable ORBIT.dmg.
hdiutil convert "$rw_dmg" -format UDZO -imagekey zlib-level=9 -o "$dmg"
rm -rf "$rw_dmg" "$staging"

# Sign the DMG with Developer ID / Apple Development if available.
identity="${ORBIT_CODESIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  identity="$(security find-identity -v -p codesigning 2>/dev/null \
    | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p; s/.*"\(Apple Development:[^"]*\)".*/\1/p' \
    | head -n 1 || true)"
fi

if [[ -n "$identity" ]]; then
  codesign --force --sign "$identity" "$dmg"
  echo "Signed $dmg with: $identity"
fi

hdiutil verify "$dmg"

size="$(du -sh "$dmg" | awk '{print $1}')"
sha="$(shasum -a 256 "$dmg" | awk '{print $1}')"
echo "Created $dmg ($size, SHA-256: $sha)"
