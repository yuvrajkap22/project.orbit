#!/bin/zsh
set -euo pipefail

root="${0:A:h:h}"
cd "$root"

# Build & sign the Apple Silicon app bundle first.
zsh Scripts/build-app.sh

app=".build/ORBIT.app"
staging=".build/dmg-staging"
dmg="ORBIT.dmg"

rm -rf "$staging" "$dmg"
mkdir -p "$staging"

ditto "$app" "$staging/ORBIT.app"
ln -s /Applications "$staging/Applications"

hdiutil create \
  -volname "Orbit" \
  -srcfolder "$staging" \
  -ov \
  -format UDZO \
  "$dmg"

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
rm -rf "$staging"

size="$(du -sh "$dmg" | awk '{print $1}')"
sha="$(shasum -a 256 "$dmg" | awk '{print $1}')"
echo "Created $dmg ($size, SHA-256: $sha)"
