#!/bin/bash
# Download a self-contained official node binary to bundle inside the .app, so end
# users need NOT install Node themselves. Homebrew's node is a thin launcher linked
# against ~25 /opt/homebrew dylibs — useless off the build machine; nodejs.org ships
# a single statically-self-contained bin/node (links only /usr/lib + /System). That's
# the one we bundle.
#
# nodejs.org has no universal build, so we lipo the arm64 and x64 downloads into one
# fat binary. Always both slices, regardless of what this build's ARCHS says: a
# universal .app has to carry a node that runs on either chip, and a single-arch dev
# build is happy to run a fat one. lipo copies each slice verbatim, so both keep the
# Node.js Foundation Developer ID signature they shipped with — nothing to re-sign.
#
# Every tarball must match the SHA-256 pinned below and the entry SHASUMS256.txt lists
# for it. That file is checked against its detached gpg signature when gpg is installed.
#
# Run by the Xcode "Fetch Node" build phase (idempotent: skips if already present and
# the right version). The result, Resources/bin/node, is gitignored and produced at build.
set -euo pipefail

# Pin an exact LTS and bump it deliberately. The CLI needs >=18 (package.json engines).
# Current LTS line: v26.13.0 ("Lithium", released 2026-10-28).
# Previous pin, Node 20 line (end of life April 2026): v20.18.1
# To revert, restore that version and its two tarball SHA-256 values below.
PINNED_NODE_VER="v26.13.0"
NODE_VER="${VIBEDUCK_NODE_VERSION:-$PINNED_NODE_VER}"
# SHA-256 of each tarball for PINNED_NODE_VER, as listed in that release's SHASUMS256.txt.
# Bump them together with the version.
NODE_SHA256_DARWIN_ARM64="d38bd5e5a2ddce6bbb5ce45e46e208337da4d51fffe611e567fd32073d6439f6"
NODE_SHA256_DARWIN_X64="525c9b29bb0263d687de60a4cec0e2a6db876a8eb032369e5795eca71e7c358e"

DIR="$(cd "$(dirname "$0")" && pwd)"
DEST="$DIR/node"
DIST_URL="https://nodejs.org/dist/${NODE_VER}"

die() { echo "fetch-node: error: $*" >&2; exit 1; }

# Exits non-zero unless the tarball's SHA-256 is the value pinned for its architecture.
verify_pinned_sha256() {
  local expected="$1" file="$2" actual
  actual="$(shasum -a 256 "$file" | awk '{ print $1 }')"
  if [ "$actual" != "$expected" ]; then
    die "pinned checksum mismatch for $(basename "$file") (pinned $expected, got $actual)"
  fi
  echo "fetch-node: pinned checksum ok for $(basename "$file")"
}

# Exits non-zero unless the tarball's SHA-256 is the one SHASUMS256.txt lists for its name.
verify_sha256() {
  local sums="$1" file="$2" name expected actual
  name="$(basename "$file")"
  expected="$(awk -v f="$name" '$2 == f { print $1 }' "$sums")"
  [ -n "$expected" ] || die "$name is not listed in SHASUMS256.txt"
  actual="$(shasum -a 256 "$file" | awk '{ print $1 }')"
  if [ "$actual" != "$expected" ]; then
    die "checksum mismatch for $name (expected $expected, got $actual)"
  fi
  echo "fetch-node: checksum ok for $name"
}

# Checks SHASUMS256.txt against its detached signature. A good signature from a
# key in the keyring passes. A missing key only warns, because the SHA-256 check
# still applies. Any other result fails.
verify_sums_signature() {
  local sums="$1" sig="$2" out
  if ! command -v gpg >/dev/null 2>&1; then
    echo "fetch-node: warning: gpg is not installed, SHASUMS256.txt signature not checked" >&2
    return 0
  fi
  out="$(gpg --batch --status-fd 1 --verify "$sig" "$sums" 2>&1 || true)"
  if [[ "$out" == *"[GNUPG:] GOODSIG "* ]]; then
    echo "fetch-node: SHASUMS256.txt signature ok"
  elif [[ "$out" == *"[GNUPG:] NO_PUBKEY "* ]]; then
    echo "fetch-node: warning: Node release key not in your keyring, signature not checked (keys: https://github.com/nodejs/release-keys)" >&2
  else
    die "SHASUMS256.txt signature check failed: $out"
  fi
}

fetch_node() {
  # The pins describe one release, so an override to another version has no checksums to check against.
  [ "$NODE_VER" = "$PINNED_NODE_VER" ] \
    || die "VIBEDUCK_NODE_VERSION=$NODE_VER has no pinned SHA-256 values; pin them in fetch-node.sh first"

  # Skip the download if we already have the pinned version with both slices. The
  # binary itself is the state — no marker file to fall out of sync with it.
  if [ -x "$DEST" ] && "$DEST" --version 2>/dev/null | grep -qx "$NODE_VER" \
     && lipo -archs "$DEST" 2>/dev/null | grep -qw arm64 \
     && lipo -archs "$DEST" 2>/dev/null | grep -qw x86_64; then
    echo "fetch-node: $NODE_VER (universal) already present — skipping."
    return 0
  fi

  local work arch tarball pinned
  work="$(mktemp -d)"
  # Double quotes expand the path now: the trap runs after this function's locals are gone.
  trap "rm -rf \"$work\"" EXIT

  curl -fsSL "$DIST_URL/SHASUMS256.txt" -o "$work/SHASUMS256.txt"
  curl -fsSL "$DIST_URL/SHASUMS256.txt.sig" -o "$work/SHASUMS256.txt.sig"
  verify_sums_signature "$work/SHASUMS256.txt" "$work/SHASUMS256.txt.sig"

  for arch in arm64 x64; do
    tarball="node-${NODE_VER}-darwin-${arch}.tar.gz"
    case "$arch" in
      arm64) pinned="$NODE_SHA256_DARWIN_ARM64" ;;
      x64) pinned="$NODE_SHA256_DARWIN_X64" ;;
    esac
    echo "fetch-node: downloading $DIST_URL/$tarball"
    curl -fsSL "$DIST_URL/$tarball" -o "$work/$tarball"
    verify_pinned_sha256 "$pinned" "$work/$tarball"
    verify_sha256 "$work/SHASUMS256.txt" "$work/$tarball"
    # Extract just the binary — we don't ship npm/npx/headers, only the runtime.
    tar xzf "$work/$tarball" -C "$work" --strip-components=2 \
      "node-${NODE_VER}-darwin-${arch}/bin/node"
    mv "$work/node" "$work/node-$arch"
  done

  lipo -create "$work/node-arm64" "$work/node-x64" -output "$work/node-universal"
  mkdir -p "$DIR"
  mv "$work/node-universal" "$DEST"
  chmod 0755 "$DEST"
  echo "fetch-node: installed $("$DEST" --version) ($(lipo -archs "$DEST")) → $DEST"
}

# Sourcing the file (for example, to test verify_sha256) defines the functions only.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  fetch_node "$@"
fi
