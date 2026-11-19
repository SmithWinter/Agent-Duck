#!/bin/bash
# Fetch the pinned converter engine (the viaduct CLI) from its private GitHub release
# and unpack its package/ folder into Resources/engine. Xcode copies that folder into
# the .app as a folder reference, so the app runs the engine it was built with and
# never downloads one at runtime.
#
# The version and the sha512 integrity come from Sources/Core/EnginePin.swift, the only
# place they are set. The downloaded tarball must match that integrity before anything
# is unpacked, and its package.json must report the pinned version.
#
# The tarball is cached under .build/engine-cache. A cached copy is trusted only after
# it passes the same integrity check again.
#
# Run by the Xcode "Fetch Engine" build phase. Idempotent: it skips the work when
# Resources/engine already holds the pinned version, recorded by the .pinned stamp the
# last fetch wrote. Resources/engine is gitignored and produced at build.
set -euo pipefail

REPO="SmithWinter/Viaduct-CLI"
DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$DIR/../.." && pwd)"
PIN_FILE="$ROOT/Sources/Core/EnginePin.swift"
DEST="$ROOT/Resources/engine"
CACHE="$ROOT/.build/engine-cache"

VERSION=""
INTEGRITY=""
GH=""
WORK=""

die() { echo "fetch-engine: error: $*" >&2; exit 1; }

# Prints the string constant `name` from EnginePin.swift, or dies when it is absent.
pin_value() {
  local name="$1" value
  value="$(sed -n -E "s/^[[:space:]]*static let $name = \"([^\"]*)\".*/\1/p" "$PIN_FILE")"
  [ -n "$value" ] || die "could not read '$name' from ${PIN_FILE#"$ROOT"/}"
  printf '%s' "$value"
}

# Prints the "version" field of a package.json, or fails.
package_version() {
  python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1], encoding="utf-8"))["version"])' "$1" 2>/dev/null
}

# Exits non-zero unless the file's sha512 SRI string equals the pinned integrity.
verify_integrity() {
  local actual
  actual="sha512-$(openssl dgst -sha512 -binary "$1" | base64 | tr -d '\n')"
  [ "$actual" = "$INTEGRITY" ]
}

# gh is resolved by absolute path because Xcode build scripts run without the user's shell PATH.
resolve_gh() {
  local candidate
  # PATH first: a CI runner installs gh somewhere else (/usr/bin, or a tool cache),
  # and the two Homebrew paths alone would miss it.
  if candidate="$(command -v gh 2>/dev/null)" && [ -x "$candidate" ]; then
    GH="$candidate"
    return 0
  fi
  for candidate in /opt/homebrew/bin/gh /usr/local/bin/gh; do
    if [ -x "$candidate" ]; then
      GH="$candidate"
      return 0
    fi
  done
  die "GitHub CLI not found on PATH, at /opt/homebrew/bin/gh or at /usr/local/bin/gh; install it (brew install gh) and run gh auth login"
}

# True when Resources/engine already holds exactly the pinned engine.
up_to_date() {
  [ -f "$DEST/.pinned" ] && [ -f "$DEST/dist/cli.js" ] && [ -f "$DEST/package.json" ] || return 1
  [ "$(cat "$DEST/.pinned")" = "$VERSION $INTEGRITY" ] || return 1
  [ "$(package_version "$DEST/package.json")" = "$VERSION" ]
}

# Leaves the verified tarball at the cache path, downloading it when it is missing.
fetch_tarball() {
  local tarball="$CACHE/viaduct-$VERSION.tgz"
  mkdir -p "$CACHE"
  if [ -f "$tarball" ]; then
    if verify_integrity "$tarball"; then
      echo "fetch-engine: cached viaduct-$VERSION.tgz matches the pin"
      return 0
    fi
    echo "fetch-engine: cached viaduct-$VERSION.tgz does not match the pin, downloading again"
    rm -f "$tarball"
  fi

  echo "fetch-engine: downloading viaduct-$VERSION.tgz from $REPO (release v$VERSION)"
  "$GH" release download "v$VERSION" --repo "$REPO" --pattern "viaduct-$VERSION.tgz" --dir "$WORK" \
    || die "gh could not download viaduct-$VERSION.tgz from $REPO; check 'gh auth status' and access to the repository"
  [ -f "$WORK/viaduct-$VERSION.tgz" ] || die "release v$VERSION of $REPO has no viaduct-$VERSION.tgz asset"
  verify_integrity "$WORK/viaduct-$VERSION.tgz" \
    || die "viaduct-$VERSION.tgz does not match the pinned sha512 in ${PIN_FILE#"$ROOT"/}; nothing was unpacked"
  echo "fetch-engine: pinned checksum ok for viaduct-$VERSION.tgz"
  mv "$WORK/viaduct-$VERSION.tgz" "$tarball"
}

# Unpacks package/ from the verified tarball and swaps it into Resources/engine.
install_package() {
  local tarball="$CACHE/viaduct-$VERSION.tgz" stage="$WORK/stage" found
  mkdir -p "$stage"
  tar -xzf "$tarball" -C "$stage" package || die "could not unpack viaduct-$VERSION.tgz"
  [ -f "$stage/package/package.json" ] || die "viaduct-$VERSION.tgz has no package/package.json"
  found="$(package_version "$stage/package/package.json")" \
    || die "could not read the version from viaduct-$VERSION.tgz package/package.json"
  [ "$found" = "$VERSION" ] || die "viaduct-$VERSION.tgz package.json says $found, not the pinned $VERSION"
  [ -f "$stage/package/dist/cli.js" ] || die "viaduct-$VERSION.tgz has no package/dist/cli.js"

  rm -rf "$DEST"
  mkdir -p "$(dirname "$DEST")"
  mv "$stage/package" "$DEST"
  printf '%s %s\n' "$VERSION" "$INTEGRITY" > "$DEST/.pinned"
  echo "fetch-engine: installed viaduct $VERSION → ${DEST#"$ROOT"/}"
}

fetch_engine() {
  VERSION="$(pin_value version)"
  INTEGRITY="$(pin_value integrity)"
  [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] \
    || die "pinned version '$VERSION' is not a semver version"
  [[ "$INTEGRITY" =~ ^sha512-[A-Za-z0-9+/]+=*$ ]] \
    || die "pinned integrity is not a sha512 SRI string"

  if up_to_date; then
    echo "fetch-engine: viaduct $VERSION already in place — skipping."
    return 0
  fi

  resolve_gh
  command -v openssl >/dev/null 2>&1 || die "openssl is required to check the engine tarball"
  WORK="$(mktemp -d)"
  trap 'rm -rf "$WORK"' EXIT

  fetch_tarball
  install_package
}

# Sourcing the file (for example, to test a helper) defines the functions only.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  fetch_engine "$@"
fi
