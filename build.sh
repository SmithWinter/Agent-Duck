#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
REL="$ROOT/build/Build/Products/Release"
WORK="/private/tmp/viaduct-dev"
APP="$WORK/Viaduct.app"
APPEX="$APP/Contents/PlugIns/ViaductExtension.appex"
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
EXT_ENT="$ROOT/Extension/ViaductExtension.entitlements"
APP_ENT="$ROOT/Viaduct.entitlements"
DEST="/Applications/Viaduct.app"

echo "==> 1. Generating Xcode project via XcodeGen..."
xcodegen generate

echo "==> 2. Building Viaduct v1.4.0 (Universal arm64 + x86_64)..."
rm -rf "$REL"
xcodebuild -project "$ROOT/Viaduct.xcodeproj" -scheme Viaduct \
  -configuration Release -derivedDataPath "$ROOT/build" \
  -destination 'generic/platform=macOS' \
  CODE_SIGNING_ALLOWED=NO

echo "==> 3. Staging to $WORK for signing..."
rm -rf "$WORK" && mkdir -p "$WORK"
ditto "$REL/Viaduct.app" "$APP"

# Tìm chứng chỉ Apple Development trong Keychain
SIGN_ID="$(security find-identity -v -p codesigning 2>/dev/null | grep 'Apple Development' | head -1 | grep -oE '[A-F0-9]{40}' || true)"

if [ -n "$SIGN_ID" ]; then
  SIGN_IDENTITY="$SIGN_ID"
  echo "==> 4. Signing with Apple Development ID ($SIGN_ID)..."
else
  SIGN_IDENTITY="-"
  echo "==> 4. No Apple Development identity found — falling back to ad-hoc signing (-)..."
fi

xattr -cr "$APP"

# Ký inside-out từ Frameworks, Extension con đến Main App Bundle với đúng Entitlements
if [ -d "$SPARKLE" ]; then
  for item in "$SPARKLE/Versions/B/XPCServices/"*.xpc \
              "$SPARKLE/Versions/B/Updater.app" \
              "$SPARKLE/Versions/B/Autoupdate"; do
    [ -e "$item" ] || continue
    codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$item"
  done
  codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$SPARKLE"
fi

codesign --force --sign "$SIGN_IDENTITY" --timestamp=none \
  --entitlements "$EXT_ENT" "$APPEX"

codesign --force --sign "$SIGN_IDENTITY" --timestamp=none \
  --entitlements "$APP_ENT" "$APP"

codesign --verify --deep "$APP"

echo "==> 5. Replacing /Applications/Viaduct.app..."
killall Viaduct 2>/dev/null || true
sleep 1
rm -rf "$DEST"
ditto "$APP" "$DEST"
codesign --verify --deep "$DEST"

rm -rf "$REL/Viaduct.app" "$WORK"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "$DEST" >/dev/null 2>&1 || true

echo "==> Successfully installed Viaduct 1.4.0 to $DEST!"
echo "==> Signature: $SIGN_IDENTITY"
echo "==> Architecture: $(lipo -archs "$DEST/Contents/MacOS/Viaduct")"
echo "==> Version: $(defaults read "$DEST/Contents/Info.plist" CFBundleShortVersionString)"

echo "==> Launching Viaduct..."
open "$DEST"
