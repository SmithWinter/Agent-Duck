#!/bin/bash
# Re-sign all converted Safari extensions in ~/Applications with Apple Development ID
set -euo pipefail

SIGN_ID="$(security find-identity -v -p codesigning 2>/dev/null | grep 'Apple Development' | head -1 | grep -oE '[A-F0-9]{40}' || true)"

if [ -z "$SIGN_ID" ]; then
  echo "❌ Error: No Apple Development identity found in Keychain."
  exit 1
fi

echo "==> Using Apple Development ID: $SIGN_ID"

COUNT=0
for app in "$HOME/Applications/"*.app; do
  [ -e "$app" ] || continue
  # Kiểm tra xem có phải extension do Viaduct tạo ra (chứa PlugIns/*.appex)
  if [ -d "$app/Contents/PlugIns" ]; then
    echo "----------------------------------------"
    echo "==> Re-signing: $(basename "$app")"
    
    # 1. Clear extended attributes
    xattr -cr "$app"
    
    # 2. Ký inside-out: PlugIns/*.appex trước
    for appex in "$app/Contents/PlugIns/"*.appex; do
      [ -e "$appex" ] || continue
      echo "  -> Signing extension: $(basename "$appex")"
      codesign --force --sign "$SIGN_ID" --timestamp=none "$appex"
    done
    
    # 3. Ký Main App bundle
    echo "  -> Signing app bundle..."
    codesign --force --sign "$SIGN_ID" --timestamp=none "$app"
    
    # 4. Xác thực chữ ký
    codesign --verify --deep "$app"
    
    # 5. Cập nhật với LaunchServices
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app" >/dev/null 2>&1 || true
    
    COUNT=$((COUNT + 1))
    echo "  ✅ Done!"
  fi
done

echo "========================================"
echo "🎉 Successfully re-signed $COUNT extensions with your Apple Development identity!"
