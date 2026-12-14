#!/bin/bash
# Re-sign converted Safari extension host apps with an Apple Development identity.
# Native Safari extensions (App Store or another developer's — their own bundle id)
# are refused, never signed: re-signing one fails or breaks its receipt.
#
# Usage:
#   scripts/re-sign.sh                         re-sign every ~/Applications/*.app that contains Contents/PlugIns
#   scripts/re-sign.sh <App.app> [more...]     re-sign only the given .app bundles
#
# Each bundle is signed inside-out: PlugIns/*.appex first, then the host app.
# A bundle keeps its current entitlements. If it has no app-sandbox entitlement
# (e.g. stripped by an older run of this script), the standard Safari web-extension
# set is restored, because Safari ignores an appex that is not sandboxed.
#
# A refused or failed bundle does not stop the batch: the sweep continues with the
# next app, and the script exits non-zero at the end if any app was skipped.
set -euo pipefail

SIGN_ID="$(security find-identity -v -p codesigning 2>/dev/null | grep 'Apple Development' | head -1 | grep -oE '[A-F0-9]{40}' || true)"

# Without an Apple Development certificate, sign ad-hoc ("-"). Safari only loads
# ad-hoc extensions while Allow Unsigned Extensions is on in the Develop menu.
if [ -z "$SIGN_ID" ]; then
  echo "⚠️  Warning: No Apple Development identity found in Keychain; signing ad-hoc." >&2
  echo "    Safari only loads ad-hoc extensions while Allow Unsigned Extensions is on." >&2
  SIGN_ID="-"
fi

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
SANDBOX_KEY="com.apple.security.app-sandbox"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
CURRENT_ENT="$TMP_DIR/current-entitlements.plist"
DEFAULT_ENT="$TMP_DIR/default-entitlements.plist"

cat > "$DEFAULT_ENT" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.security.app-sandbox</key>
	<true/>
	<key>com.apple.security.files.user-selected.read-only</key>
	<true/>
	<key>com.apple.security.network.client</key>
	<true/>
</dict>
</plist>
PLIST

echo "==> Using Apple Development ID: $SIGN_ID"

# Writes the bundle's current entitlements (XML plist) to $2. The file is empty when there are none.
dump_entitlements() {
  codesign -d --entitlements :- "$1" > "$2" 2>/dev/null || true
}

has_sandbox() {
  grep -q "$SANDBOX_KEY" "$1"
}

# Signs one bundle (appex or app), keeping its entitlements or restoring the Safari set.
sign_bundle() {
  local target="$1"

  dump_entitlements "$target" "$CURRENT_ENT"
  if has_sandbox "$CURRENT_ENT"; then
    codesign --force --sign "$SIGN_ID" --timestamp=none --entitlements "$CURRENT_ENT" "$target" || return 1
  else
    codesign --force --sign "$SIGN_ID" --timestamp=none --entitlements "$DEFAULT_ENT" "$target" || return 1
    echo "     entitlements restored for $(basename "$target") (app-sandbox, files.user-selected.read-only, network.client)"
  fi
}

COUNT=0
REFUSED=0

# True when the app carries a readable bundle id that is not one this app or the
# engine assigns to converted extensions (com.agentduck.*, and the com.vibeduck.*
# or com.viaduct.* an app converted before the rename still has). An empty or
# unreadable id is NOT native: a bundle we cannot name is not refused.
is_native_host() {
  local bid
  bid="$(plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist" 2>/dev/null || true)"
  [ -n "$bid" ] || return 1
  case "$bid" in
    com.agentduck.*|com.vibeduck.*|com.viaduct.*) return 1 ;;
    *) return 0 ;;
  esac
}

resign_app() {
  local app="$1"
  local appex

  echo "----------------------------------------"
  echo "==> Re-signing: $(basename "$app")"

  # 0. Refuse native Safari extensions before touching anything
  if is_native_host "$app"; then
    echo "❌ Refusing: $(basename "$app") is a native Safari extension (bundle id $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null)), not one converted by Agent Duck. Not re-signing it." >&2
    return 1
  fi

  # 1. Clear extended attributes
  xattr -cr "$app" || return 1

  # 2. Inside-out: PlugIns/*.appex first
  for appex in "$app/Contents/PlugIns/"*.appex; do
    [ -e "$appex" ] || continue
    echo "  -> Signing extension: $(basename "$appex")"
    sign_bundle "$appex" || return 1
    # Make Safari re-read the extension; failure is not fatal
    pluginkit -a "$appex" >/dev/null 2>&1 || true
  done

  # 3. Host app bundle
  echo "  -> Signing app bundle..."
  sign_bundle "$app" || return 1

  # 4. Verify signature
  if ! codesign --verify --deep "$app"; then
    echo "❌ Error: signature verification failed for $(basename "$app")." >&2
    return 1
  fi

  # 5. Each appex must still be sandboxed, otherwise Safari hides it
  for appex in "$app/Contents/PlugIns/"*.appex; do
    [ -e "$appex" ] || continue
    dump_entitlements "$appex" "$CURRENT_ENT"
    if ! has_sandbox "$CURRENT_ENT"; then
      echo "❌ Error: $(basename "$appex") is missing $SANDBOX_KEY after signing." >&2
      return 1
    fi
  done

  # 6. Update LaunchServices
  "$LSREGISTER" -f "$app" >/dev/null 2>&1 || true

  COUNT=$((COUNT + 1))
  echo "  ✅ Done!"
}

if [ "$#" -gt 0 ]; then
  for app in "$@"; do
    if [ ! -d "$app/Contents/PlugIns" ]; then
      echo "❌ Error: not a converted extension host app (no Contents/PlugIns): $app" >&2
      REFUSED=$((REFUSED + 1))
      continue
    fi
    resign_app "$app" || REFUSED=$((REFUSED + 1))
  done
else
  for app in "$HOME/Applications/"*.app; do
    [ -d "$app/Contents/PlugIns" ] || continue
    resign_app "$app" || REFUSED=$((REFUSED + 1))
  done
fi

echo "========================================"
if [ "$REFUSED" -gt 0 ]; then
  echo "⚠️  Re-signed $COUNT app bundle(s); skipped $REFUSED (refused or failed, see above)."
  exit 1
fi
echo "🎉 Successfully re-signed $COUNT app bundle(s) with your Apple Development identity!"
