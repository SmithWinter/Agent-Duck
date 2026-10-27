#!/bin/bash
# Build a distributable Viaduct.dmg with pixel-perfect Retina & standard scalable background, app and /Applications symlink.
# Native hdiutil + AppleScript, no third-party tooling.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"   # repo root (this script lives in dmg/)
cd "$ROOT"                                  # so the bg renderer finds its assets

DEFAULT_APP="$ROOT/build/Build/Products/Release/Viaduct.app"
if [ ! -d "$DEFAULT_APP" ] && [ -d "/Applications/Viaduct.app" ]; then
  DEFAULT_APP="/Applications/Viaduct.app"
fi
APP="${1:-$DEFAULT_APP}"

[ -d "$APP" ] || { echo "FAILED: app not found at $APP (run ./build.sh first)"; exit 1; }

VOL="Install Viaduct"
OUT="$ROOT/Viaduct.dmg"

STAGE="$(mktemp -d)"
RW="$(mktemp -u).dmg"
cleanup() {
  umount -f "/Volumes/$VOL" >/dev/null 2>&1 || true
  hdiutil detach "/Volumes/$VOL" -force >/dev/null 2>&1 || true
  rm -rf "$STAGE" "$RW"
}
trap cleanup EXIT

echo "==> Rendering scalable multi-resolution (1x @ 72 DPI + 2x @ 144 DPI) background via Swift..."
swift "$ROOT/dmg/make-dmg-bg.swift" >/dev/null

echo "==> Staging app and background..."
ditto "$APP" "$STAGE/Viaduct.app"
ln -s /Applications "$STAGE/Applications"
mkdir -p "$STAGE/.background"
touch "$STAGE/.metadata_never_index"

# Multi-resolution TIFF for native Finder scaling across 1x standard and 2x Retina screens
if [ -f "$ROOT/dmg/dmg-bg.tiff" ]; then
  tiffutil -lzw "$ROOT/dmg/dmg-bg.tiff" -out "$STAGE/.background/bg.tiff"
  BG_FILE=".background:bg.tiff"
else
  cp "$ROOT/dmg/dmg-bg.png" "$STAGE/.background/bg.png"
  BG_FILE=".background:bg.png"
fi
cp "$ROOT/dmg/dmg-bg.png" "$STAGE/.background/bg.png"

# Đảm bảo thư mục .background ẩn hoàn toàn với Finder
chflags hidden "$STAGE/.background"
chflags hidden "$STAGE/.metadata_never_index"
if which SetFile >/dev/null 2>&1; then
  SetFile -a V "$STAGE/.background"
  SetFile -a V "$STAGE/.metadata_never_index"
fi

echo "==> Creating writable disk image..."
hdiutil create -srcfolder "$STAGE" -volname "$VOL" -fs HFS+ \
  -format UDRW -ov "$RW" >/dev/null
hdiutil attach "$RW" -mountpoint "/Volumes/$VOL" -nobrowse >/dev/null

echo "==> Laying out Finder window..."
osascript <<EOF
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 820, 540}
    set theViewOptions to the icon view options of container window
    set arrangement of theViewOptions to not arranged
    set icon size of theViewOptions to 96
    set background picture of theViewOptions to file "$BG_FILE"
    set position of item "Viaduct.app" of container window to {150, 240}
    set position of item "Applications" of container window to {470, 240}
    update without registering applications
    delay 1
    close
  end tell
end tell
EOF

echo "==> Compressing DMG..."
sync
sleep 1
for i in 1 2 3 4 5; do
  hdiutil detach "/Volumes/$VOL" >/dev/null 2>&1 && break
  diskutil unmount force "/Volumes/$VOL" >/dev/null 2>&1 && break
  umount -f "/Volumes/$VOL" >/dev/null 2>&1 && break
  sleep 1
done
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -ov -o "$OUT" >/dev/null

echo "==> Done: $OUT ($(du -h "$OUT" | cut -f1))"
