#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
# Everything below uses paths relative to the repo, so the script has to run
# from there: `bash /path/to/build.sh` from anywhere else otherwise dies with
# "spec not found" at xcodegen.
cd "$ROOT"
REL="$ROOT/build/Build/Products/Release"
WORK="/private/tmp/vibeduck-dev"
APP="$WORK/Agent Duck.app"
APPEX="$APP/Contents/PlugIns/VibeduckExtension.appex"
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
EXT_ENT="$ROOT/Extension/VibeduckExtension.entitlements"
APP_ENT="$ROOT/Vibeduck.entitlements"
DEST="/Applications/Agent Duck.app"

# The marketing version lives in project.yml; read it so the messages never drift from the build.
VERSION="$(sed -nE 's/^[[:space:]]*MARKETING_VERSION:[[:space:]]*"?([^"]+)"?.*/\1/p' "$ROOT/project.yml" | head -1)"
[ -n "$VERSION" ] || { echo "error: MARKETING_VERSION not found in $ROOT/project.yml" >&2; exit 1; }

echo "==> 1. Fetching the pinned engine, then generating the Xcode project..."
/bin/bash "$ROOT/Resources/bin/fetch-engine.sh"
xcodegen generate

echo "==> 2. Building Agent Duck v$VERSION (Universal arm64 + x86_64)..."
rm -rf "$REL"
xcodebuild -project "$ROOT/Vibeduck.xcodeproj" -scheme Vibeduck \
  -configuration Release -derivedDataPath "$ROOT/build" \
  -destination 'generic/platform=macOS' \
  CODE_SIGNING_ALLOWED=NO

echo "==> 3. Staging to $WORK for signing..."
rm -rf "$WORK" && mkdir -p "$WORK"
ditto "$REL/Agent Duck.app" "$APP"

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

codesign --force --sign "$SIGN_IDENTITY" --timestamp=none --options runtime \
  --entitlements "$EXT_ENT" "$APPEX"

codesign --force --sign "$SIGN_IDENTITY" --timestamp=none --options runtime \
  --entitlements "$APP_ENT" "$APP"

codesign --verify --deep "$APP"

echo "==> 5. Replacing /Applications/Agent Duck.app..."
# Stop only the installed app. A Dev build runs the same executable name from another
# path, so killall would stop it too. The pattern matches the installed executable's
# full path (dots escaped), followed by arguments or the end of the command line.
INSTALLED_PATTERN="^${DEST//./[.]}/Contents/MacOS/Agent Duck( |\$)"
if pkill -f "$INSTALLED_PATTERN" 2>/dev/null; then
  for _ in $(seq 1 50); do
    pgrep -f "$INSTALLED_PATTERN" >/dev/null 2>&1 || break
    sleep 0.2
  done
  if pgrep -f "$INSTALLED_PATTERN" >/dev/null 2>&1; then
    echo "error: $DEST is still running after SIGTERM; quit it and run again" >&2
    exit 1
  fi
fi
rm -rf "$DEST"
ditto "$APP" "$DEST"
codesign --verify --deep "$DEST"

rm -rf "$REL/Agent Duck.app" "$WORK"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "$DEST" >/dev/null 2>&1 || true

echo "==> Successfully installed Agent Duck $VERSION to $DEST!"
echo "==> Signature: $SIGN_IDENTITY"
echo "==> Architecture: $(lipo -archs "$DEST/Contents/MacOS/Agent Duck")"
echo "==> Version: $(defaults read "$DEST/Contents/Info.plist" CFBundleShortVersionString)"

echo "==> Launching Agent Duck..."
open "$DEST"
