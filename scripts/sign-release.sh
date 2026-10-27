#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KEY_FILE="$ROOT/sparkle-private-key.txt"
SIGN_TOOL="$ROOT/build/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update"

if [ ! -f "$KEY_FILE" ]; then
  echo "Error: $KEY_FILE not found."
  exit 1
fi

if [ $# -lt 1 ]; then
  echo "Usage: $0 <path-to-update-file.dmg>"
  exit 1
fi

DMG_FILE="$1"
if [ ! -f "$DMG_FILE" ]; then
  echo "Error: File $DMG_FILE does not exist."
  exit 1
fi

SIZE=$(stat -f%z "$DMG_FILE")
SIG=$(cat "$KEY_FILE" | "$SIGN_TOOL" -f - -p "$DMG_FILE")

echo "============================================="
echo "Sparkle Signature for $DMG_FILE:"
echo "sparkle:edSignature=\"$SIG\""
echo "length=\"$SIZE\""
echo "============================================="
