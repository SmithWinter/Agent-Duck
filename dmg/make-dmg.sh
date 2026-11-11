#!/bin/bash
# Build a distributable Agent Duck.dmg with pixel-perfect Retina & standard scalable background, app and /Applications symlink.
# Native hdiutil + AppleScript, no third-party tooling.
#
# Usage: dmg/make-dmg.sh [app] [version]
#   version  stamps the release into the file name and the volume name, so two
#            DMGs on one disk are told apart. Without it the output is the plain
#            Agent Duck.dmg a local build makes.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"   # repo root (this script lives in dmg/)
cd "$ROOT"                                  # so the bg renderer finds its assets

APP="${1:-$ROOT/build/Build/Products/Release/Agent Duck.app}"
VERSION="${2:-}"

[ -d "$APP" ] || { echo "FAILED: app not found at $APP (run ./build.sh first)"; exit 1; }

VOL="Install Agent Duck"
OUT="$ROOT/Agent Duck.dmg"
if [ -n "$VERSION" ]; then
  VOL="Install Agent Duck $VERSION"
  OUT="$ROOT/Agent-Duck-$VERSION.dmg"
fi

# Ensure no stale volume is attached
if [ -d "/Volumes/$VOL" ]; then
  hdiutil detach "/Volumes/$VOL" -force >/dev/null 2>&1 || true
fi

STAGE="$(mktemp -d)"
RW="$(mktemp -u).dmg"
DEV=""

cleanup() {
  if [ -n "$DEV" ]; then
    hdiutil detach "$DEV" -force >/dev/null 2>&1 || true
  fi
  rm -rf "$STAGE" "$RW"
}
trap cleanup EXIT

echo "==> Preparing scalable multi-resolution background (1x @ 620x420 baseline)..."
swift "$ROOT/dmg/make-dmg-bg.swift"

echo "==> Staging app and background..."
ditto "$APP" "$STAGE/Agent Duck.app"
ln -s /Applications "$STAGE/Applications"
mkdir -p "$STAGE/.background"

# Finder requires .background/bg.png for icon view background
cp "$ROOT/dmg/dmg-bg.png" "$STAGE/.background/bg.png"
if [ -f "$ROOT/dmg/dmg-bg.tiff" ]; then
  tiffutil -lzw "$ROOT/dmg/dmg-bg.tiff" -out "$STAGE/.background/bg.tiff"
fi

# Đảm bảo thư mục .background ẩn hoàn toàn với Finder
chflags hidden "$STAGE/.background"
if which SetFile >/dev/null 2>&1; then
  SetFile -a V "$STAGE/.background"
fi

echo "==> Creating writable disk image..."
hdiutil create -srcfolder "$STAGE" -volname "$VOL" -fs HFS+ \
  -format UDRW -ov "$RW" >/dev/null

ATTACH_OUT="$(hdiutil attach "$RW" -mountpoint "/Volumes/$VOL")"
DEV="$(echo "$ATTACH_OUT" | grep '/dev/disk' | head -n 1 | awk '{print $1}')"

echo "==> Laying out Finder window (zero-scroll bounds & safe zone positions)..."
osascript <<EOF
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    -- Bounds: 620 width, 448 height (420 content area + 28 titlebar) => hoàn toàn triệt tiêu thanh cuộn
    set the bounds of container window to {200, 120, 820, 568}
    set theViewOptions to the icon view options of container window
    set arrangement of theViewOptions to not arranged
    set icon size of theViewOptions to 96
    set background picture of theViewOptions to file ".background:bg.png"
    set position of item "Agent Duck.app" of container window to {150, 240}
    set position of item "Applications" of container window to {470, 240}
    
    -- Gom các thư mục ẩn vào Safe Zone ở góc dưới, hoàn toàn trong viewport 420px (không gây scrollbar)
    try
      set position of item ".background" of container window to {80, 340}
    end try
    try
      set position of item ".fseventsd" of container window to {310, 340}
    end try
    try
      set position of item ".metadata_never_index" of container window to {540, 340}
    end try
    try
      set position of item ".Trashes" of container window to {540, 340}
    end try
    
    update without registering applications
    delay 2
    close
  end tell
end tell
EOF

# Verify .DS_Store captured the background
if [ -f "/Volumes/$VOL/.DS_Store" ]; then
  echo "==> Verified Finder .DS_Store created successfully."
else
  echo "==> Warning: .DS_Store not found on volume."
fi

echo "==> Ejecting temporary volume..."
sync
sleep 2
# The image has to be off the mount table before it is compressed: converting an image
# that is still mounted can produce a DMG that does not match what was laid out. A plain
# detach is retried for a few seconds, then forced, and the run stops if the volume is
# still attached rather than compressing it anyway.
for i in 1 2 3 4 5 6 7 8 9 10; do
  hdiutil detach "$DEV" >/dev/null 2>&1 && { DEV=""; break; }
  sleep 1
done
if [ -n "$DEV" ]; then
  if hdiutil detach "$DEV" -force >/dev/null 2>&1; then
    DEV=""
  fi
fi
[ -z "$DEV" ] || { echo "FAILED: could not detach $DEV; detach it by hand and run again"; exit 1; }

echo "==> Compressing DMG..."
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -ov -o "$OUT" >/dev/null

echo "==> Done: $OUT ($(du -h "$OUT" | cut -f1))"
