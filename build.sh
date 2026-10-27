#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"

echo "==> Generating Xcode Project via XcodeGen..."
xcodegen generate

echo "==> Building ViaductOpenGUI (Universal: arm64 + x86_64)..."
xcodebuild -project "$ROOT/ViaductOpenGUI.xcodeproj" \
  -scheme ViaductOpenGUI \
  -configuration Release \
  -derivedDataPath "$ROOT/build" \
  -destination 'generic/platform=macOS' \
  CODE_SIGNING_ALLOWED=NO

echo "==> Build complete! Output at $ROOT/build/Build/Products/Release/ViaductOpenGUI.app"
