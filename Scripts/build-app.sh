#!/bin/zsh
set -euo pipefail

root="${0:A:h:h}"
cd "$root"

swift Scripts/render-icon.swift ORBIT/Resources/AppIcon.iconset
iconutil -c icns ORBIT/Resources/AppIcon.iconset -o ORBIT/Resources/AppIcon.icns
swift build -c release --arch arm64

binary=".build/arm64-apple-macosx/release/Orbit"
if [[ ! -f "$binary" ]]; then
  binary=".build/release/Orbit"
fi

app=".build/ORBIT.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/Orbit"
cp ORBIT/Resources/Info.plist "$app/Contents/Info.plist"
cp ORBIT/Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"

archs="$(lipo -archs "$app/Contents/MacOS/Orbit")"
if [[ "$archs" != "arm64" ]]; then
  echo "Expected arm64-only executable, got: $archs" >&2
  exit 1
fi

release_mode=0
for arg in "$@"; do
  if [[ "$arg" == "--release" ]]; then
    release_mode=1
  fi
done
if [[ "${ORBIT_RELEASE:-0}" == "1" ]]; then
  release_mode=1
fi

# Note: Search WITHOUT `-v` so a self-signed certificate (e.g., "Orbit Code Signing")
# is still found even when macOS reports CSSMERR_TP_NOT_TRUSTED.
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
    echo "ERROR: Release build requires signing certificate \"$target_identity\" in Keychain (never falls back to ad-hoc)." >&2
    echo "Set ORBIT_CODESIGN_IDENTITY or create \"$target_identity\" in Keychain Access." >&2
    exit 1
  fi
  identity="$matched"
  codesign --force --deep --options runtime --timestamp=none --sign "$identity" "$app"
  codesign --verify --deep --strict "$app"
  echo "Built $app ($archs, RELEASE signed with: $identity)."
else
  if [[ -z "$identity" ]]; then
    identity="$(find_signing_identity "Orbit Code Signing")"
  fi
  if [[ -z "$identity" ]]; then
    identity="$(security find-identity -v -p codesigning 2>/dev/null \
      | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p; s/.*"\(Apple Development:[^"]*\)".*/\1/p' \
      | head -n 1 || true)"
  fi

  if [[ -n "$identity" ]]; then
    codesign --force --deep --options runtime --timestamp=none --sign "$identity" "$app"
    codesign --verify --deep --strict "$app"
    echo "Built $app ($archs, signed with: $identity)."
  else
    codesign --force --deep --sign - "$app"
    codesign --verify --deep --strict "$app"
    echo "Built $app ($archs, ad-hoc signed; TCC permissions will reset on rebuild)."
  fi
fi
