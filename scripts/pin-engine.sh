#!/usr/bin/env bash
# Pin the viaduct engine to one release of the private SmithWinter/Viaduct-CLI repo.
#
# Usage: scripts/pin-engine.sh <version>
#
# Downloads the release asset viaduct-<version>.tgz from the GitHub release v<version>
# with gh, computes its sha512 SRI string, checks that its package.json reports
# <version>, and rewrites Sources/Core/EnginePin.swift. Prints the diff. Run it by hand
# when the engine is deliberately bumped. The build and the app never run it.
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "usage: scripts/pin-engine.sh <version>" >&2
  exit 2
fi
VERSION="$1"
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
  echo "pin-engine: '$VERSION' is not a semver version" >&2
  exit 2
fi

REPO="SmithWinter/Viaduct-CLI"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PIN_FILE="$ROOT/Sources/Core/EnginePin.swift"

if ! command -v gh >/dev/null 2>&1; then
  echo "pin-engine: gh is required (brew install gh, then gh auth login)" >&2
  exit 1
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/pin-engine.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

echo "Downloading viaduct-${VERSION}.tgz from $REPO release v${VERSION}…"
gh release download "v$VERSION" --repo "$REPO" --pattern "viaduct-$VERSION.tgz" --dir "$WORK" \
  || { echo "pin-engine: gh could not download the release asset (check 'gh auth status' and that v$VERSION exists)" >&2; exit 1; }
TARBALL="$WORK/viaduct-$VERSION.tgz"
if [[ ! -f "$TARBALL" ]]; then
  echo "pin-engine: release v$VERSION has no viaduct-$VERSION.tgz asset" >&2
  exit 1
fi

INTEGRITY="sha512-$(openssl dgst -sha512 -binary "$TARBALL" | base64 | tr -d '\n')"
if [[ ! "$INTEGRITY" =~ ^sha512-[A-Za-z0-9+/]+=*$ ]]; then
  echo "pin-engine: computed integrity is not sha512 SRI: $INTEGRITY" >&2
  exit 1
fi

tar -xzOf "$TARBALL" package/package.json > "$WORK/package.json"
python3 -I -c '
import json, sys
found = json.load(open(sys.argv[1], encoding="utf-8"))["version"]
if found != sys.argv[2]:
    sys.exit(f"pin-engine: tarball package.json says {found}, expected {sys.argv[2]}")
' "$WORK/package.json" "$VERSION"

# The quoted heredoc keeps the Swift comment's backticks literal; the two
# placeholders are then filled in.
cat > "$WORK/EnginePin.swift.template" <<'SWIFT'
/// The viaduct engine this build bundles and runs. This is the only place the
/// engine version is set. `scripts/pin-engine.sh` rewrites these two values
/// after checking the release asset, so bump the pin with that script.
enum EnginePin {
    /// Exact version of the engine. Its release tag is `v<version>`.
    static let version = "@VERSION@"

    /// SRI integrity of that version's release asset (`sha512-<base64>`).
    static let integrity = "@INTEGRITY@"
}
SWIFT
sed -e "s|@VERSION@|$VERSION|" -e "s|@INTEGRITY@|$INTEGRITY|" \
  "$WORK/EnginePin.swift.template" > "$WORK/EnginePin.swift"

if cmp -s "$PIN_FILE" "$WORK/EnginePin.swift"; then
  echo "EnginePin.swift already pins $VERSION. No change."
  exit 0
fi
diff -u "$PIN_FILE" "$WORK/EnginePin.swift" || true
cat "$WORK/EnginePin.swift" > "$PIN_FILE"
echo "Pinned viaduct $VERSION in ${PIN_FILE#"$ROOT"/}."
