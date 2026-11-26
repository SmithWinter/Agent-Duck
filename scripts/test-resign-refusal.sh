#!/bin/bash
# Proves scripts/re-sign.sh sweeps past a refused native extension instead of
# aborting the batch: given [Native.app, NotAnApp.app], it must report the refusal
# AND still process the second argument, then exit non-zero at the end.
# Nothing is actually signed: the native app is refused before any modification,
# and the second argument is not a host app at all.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# A native Safari extension host: foreign bundle id, has Contents/PlugIns.
NATIVE="$WORK/Native.app"
mkdir -p "$NATIVE/Contents/PlugIns/Ext.appex"
cat > "$NATIVE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.example.native</string></dict></plist>
PLIST

# Not a converted host app at all (no Contents/PlugIns).
NOTAPP="$WORK/NotAnApp.app"
mkdir -p "$NOTAPP"

set +e
OUT="$("$ROOT/scripts/re-sign.sh" "$NATIVE" "$NOTAPP" 2>&1)"
CODE=$?
set -e

if [ "$CODE" -ne 1 ]; then echo "FAIL: expected exit 1, got $CODE"; echo "$OUT"; exit 1; fi
echo "$OUT" | grep -q "Refusing: Native.app" || { echo "FAIL: native refusal missing"; echo "$OUT"; exit 1; }
echo "$OUT" | grep -q "not a converted extension host app.*NotAnApp.app" \
  || { echo "FAIL: sweep stopped at the refusal, second app never processed"; echo "$OUT"; exit 1; }
echo "$OUT" | grep -q "skipped 2" || { echo "FAIL: summary must count 2 skipped"; echo "$OUT"; exit 1; }
grep -q "com.example.native" "$NATIVE/Contents/Info.plist" \
  || { echo "FAIL: refused app was modified"; exit 1; }

echo "ok: re-sign sweep continues past refusals and exits non-zero"
