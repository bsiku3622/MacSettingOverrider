#!/bin/bash
# MacSettingOverrider build — compile with SwiftPM, then assemble a .app bundle.
set -euo pipefail
cd "$(dirname "$0")"

APP="MacSettingOverrider.app"
CONFIG="${1:-release}"

echo "Building ($CONFIG)…"
swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN_DIR/MacSettingOverrider" "$APP/Contents/MacOS/MacSettingOverrider"
cp Info.plist "$APP/Contents/Info.plist"
ditto "$BIN_DIR/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"

# app icon: build .icns from the 1024 master
if [ -f icons/appicon-1024.png ]; then
  ICONSET="$(mktemp -d)/AppIcon.iconset"
  mkdir -p "$ICONSET"
  SRC=icons/appicon-1024.png
  for spec in "16 16x16" "32 16x16@2x" "32 32x32" "64 32x32@2x" \
              "128 128x128" "256 128x128@2x" "256 256x256" "512 256x256@2x" "512 512x512"; do
    set -- $spec
    sips -z "$1" "$1" "$SRC" --out "$ICONSET/icon_$2.png" >/dev/null
  done
  cp "$SRC" "$ICONSET/icon_512x512@2x.png"
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
  rm -rf "$(dirname "$ICONSET")"
fi

# Signing. A stable self-signed identity keeps the designated requirement constant
# across rebuilds; ad-hoc is the fallback when the cert isn't in the keychain.
# Do not switch identities: macOS ties Full Disk Access to it, so users would have
# to grant the permission again.
IDENTITY="DiskLens Self-Signed"
if security find-identity -p codesigning 2>/dev/null | grep -q "$IDENTITY"; then
  echo "Signing with '$IDENTITY'…"
else
  echo "Identity '$IDENTITY' not found — ad-hoc signing."
  IDENTITY="-"
fi
# Inside out, and without --deep, which would drop the entitlements of Sparkle's helpers.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
for item in "$SPARKLE"/Versions/B/XPCServices/*.xpc "$SPARKLE/Versions/B/Autoupdate" \
            "$SPARKLE/Versions/B/Updater.app" "$SPARKLE" "$APP"; do
  codesign --force --preserve-metadata=entitlements --sign "$IDENTITY" "$item"
done
codesign --verify --deep --strict "$APP"

# Launch Services re-registration so Finder picks up a rebuilt bundle.
LSREG=/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister
[ -x "$LSREG" ] && "$LSREG" -f "$PWD/$APP" 2>/dev/null || true

echo "Built ./$APP"
