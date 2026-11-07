#!/usr/bin/env bash
# Pin the viaduct engine to one npm version.
#
# Usage: scripts/pin-engine.sh <version>
#
# Reads the version's dist.integrity and tarball URL from the npm registry,
# downloads the tarball, checks its sha512 against that integrity locally, and
# rewrites Sources/Core/EnginePin.swift. Prints the diff. Run it by hand when the
# engine is deliberately bumped. The build and the app never run it.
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

PACKAGE="@magicelk235/viaduct"
REGISTRY="https://registry.npmjs.org"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PIN_FILE="$ROOT/Sources/Core/EnginePin.swift"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/pin-engine.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

echo "Reading $PACKAGE@$VERSION from the registry…"
ENCODED="${PACKAGE/\//%2F}"
curl -fsSL --proto '=https' -o "$WORK/manifest.json" "$REGISTRY/$ENCODED/$VERSION"
# -I keeps the interpreter from importing modules from the work dir or cwd.
python3 -I -c '
import json, sys
dist = json.load(open(sys.argv[1], encoding="utf-8"))["dist"]
print(dist["integrity"])
print(dist["tarball"])
' "$WORK/manifest.json" > "$WORK/dist.txt"
INTEGRITY="$(sed -n 1p "$WORK/dist.txt")"
TARBALL="$(sed -n 2p "$WORK/dist.txt")"

# The app derives the tarball URL from the version, so the registry must
# agree with that layout.
EXPECTED_TARBALL="$REGISTRY/$PACKAGE/-/viaduct-$VERSION.tgz"
if [[ "$TARBALL" != "$EXPECTED_TARBALL" ]]; then
  echo "pin-engine: registry tarball is $TARBALL, expected $EXPECTED_TARBALL" >&2
  exit 1
fi
if [[ ! "$INTEGRITY" =~ ^sha512-[A-Za-z0-9+/]+=*$ ]]; then
  echo "pin-engine: registry integrity is not sha512 SRI: $INTEGRITY" >&2
  exit 1
fi

echo "Downloading ${TARBALL}…"
curl -fsSL --proto '=https' -o "$WORK/viaduct.tgz" "$TARBALL"

ACTUAL="sha512-$(openssl dgst -sha512 -binary "$WORK/viaduct.tgz" | base64 | tr -d '\n')"
if [[ "$ACTUAL" != "$INTEGRITY" ]]; then
  echo "pin-engine: tarball sha512 does not match the registry integrity; EnginePin.swift unchanged" >&2
  echo "  registry: $INTEGRITY" >&2
  echo "  tarball:  $ACTUAL" >&2
  exit 1
fi

tar -xzOf "$WORK/viaduct.tgz" package/package.json > "$WORK/package.json"
python3 -I -c '
import json, sys
found = json.load(open(sys.argv[1], encoding="utf-8"))["version"]
if found != sys.argv[2]:
    sys.exit(f"pin-engine: tarball package.json says {found}, expected {sys.argv[2]}")
' "$WORK/package.json" "$VERSION"

# The quoted heredoc keeps the Swift comment's backticks literal; the two
# placeholders are then filled in.
cat > "$WORK/EnginePin.swift.template" <<'SWIFT'
/// The viaduct engine this build installs and runs. This is the only place the
/// engine version is set. `scripts/pin-engine.sh` rewrites these two values
/// after checking the tarball against npm, so bump the pin with that script.
enum EnginePin {
    /// Exact npm version of `@magicelk235/viaduct`.
    static let version = "@VERSION@"

    /// npm SRI integrity of that version's tarball (`sha512-<base64>`).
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
