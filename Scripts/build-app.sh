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

# Prefer a stable Apple Development / Developer ID certificate so macOS TCC permissions
# (Accessibility & Screen Recording) persist across rebuilds instead of resetting on every
# ad-hoc CDHash change. Override via ORBIT_CODESIGN_IDENTITY if multiple identities exist.
identity="${ORBIT_CODESIGN_IDENTITY:-}"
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
