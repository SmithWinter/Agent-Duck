#!/bin/bash
# Release Agent Duck <version>: build and sign the app and DMG, sign the DMG for
# Sparkle, publish it as a release of the public SmithWinter/Vibeduck-releases
# repo together with the appcast feeds, mirror the official appcast to the legacy
# Gist feed that builds up to 1.6.2 still read, check the public download and
# every feed without credentials, then tag and release the private source repo.
#
# An official release is written to appcast.xml and appcast-beta.xml alike, with
# the same signed item. appcast-beta.xml is what the Beta Channel toggle in
# Settings reads, and it carries official releases as well as betas, so a user who
# turned the toggle on keeps receiving official releases without switching it off.
#
# A beta release (--beta) writes appcast-beta.xml only. It never touches the
# official feed or the legacy Gist, so nobody on an official build can see it. Its
# version carries a -beta suffix, which is what people read; the feed and the build
# number carry the bare number, because Sparkle orders updates by that and its
# comparator stops at the first dash. Sparkle also never installs an older version,
# so a beta takes a version number of its own and the official release takes the
# next one: beta 2.0.5-beta is followed by official 2.0.6, never by official 2.0.5.
# Preflight refuses a build number that is not newer than what the feeds already
# carry, which is what keeps an official release ahead of the beta it replaces.
#
# The DMG release is created and its download verified before the appcast is
# committed, tagged or pushed. A run that fails before that point changed nothing
# any feed points at, so it can simply be run again.
#
# A real run starts only from main, at origin/main after a fetch. It also needs
# push access to the public releases repo, and an official release needs the gist
# scope with access to the legacy Gist; the preflight checks both before anything
# is built.
#
# Usage: scripts/release.sh <version> [--beta] [--dry-run] [--skip-github] [--resume]
#   --beta         publish a beta build: appcast-beta.xml instead of appcast.xml,
#                  no legacy Gist mirror, and a prerelease on GitHub. Only builds
#                  with the Beta Channel toggle on read that feed.
#   --dry-run      build, sign and package everything and print what would be
#                  published. No commit, tag, push, Gist or GitHub changes. Any
#                  branch is allowed, and the working tree may be dirty. With
#                  --resume it prints the steps a resume would take and stops.
#   --skip-github  publish the public release and feeds, but skip the release
#                  entry in the private source repo.
#   --resume       finish a release that failed after its appcast commit. HEAD must
#                  be the "chore(release): publish <version> appcast" commit, and
#                  tag v<version> must be absent or point at it. The run then pushes
#                  main and the tag, publishes the feeds and creates or updates the
#                  source release. It does not rebuild or re-upload the DMG, which
#                  the earlier run already published and verified. Every step is
#                  safe to repeat.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
export TZ=Asia/Saigon

REPO="SmithWinter/Vibeduck"
# Public repo: release assets (the DMGs) and appcast.xml on main, which is the
# SUFeedURL from 1.6.3 on.
PUBLIC_REPO="SmithWinter/Vibeduck-releases"
PUBLIC_GIT="https://github.com/$PUBLIC_REPO.git"
FEED_URL="https://raw.githubusercontent.com/$PUBLIC_REPO/main/appcast.xml"
# The feed the Beta Channel toggle selects. It carries beta builds and every
# official release, so a user who opted in keeps receiving official releases.
BETA_FEED_URL="https://raw.githubusercontent.com/$PUBLIC_REPO/main/appcast-beta.xml"
# The feed baked into 1.4.0–1.6.2. Kept in sync through the API (its git history
# is over GitHub's size quota) so those builds still find the next update.
LEGACY_GIST_ID="a1feb9c09b5c4ef563fed202b451f00f"
LEGACY_FEED_URL="https://gist.githubusercontent.com/SmithWinter/$LEGACY_GIST_ID/raw/appcast.xml"
KEY_FILE="$ROOT/sparkle-private-key.txt"
APPCAST="$ROOT/appcast.xml"
BETA_APPCAST="$ROOT/appcast-beta.xml"
RELEASE_ROOT="$ROOT/.release"
DD="$RELEASE_ROOT/dd"
SIGN_IDENTITY=""
# The app's minimum macOS, read from its Info.plist after the build. It is the
# appcast's minimumSystemVersion.
MIN_OS=""

step() { printf '\n==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# Prints what a step would do and returns true when this is a dry run. Every function
# that changes something outside the working tree asks this first, so a dry run cannot
# publish even when a new path reaches one of them.
dry_run_skip() {
  [ "$DRY_RUN" = 1 ] || return 1
  printf 'would %s (dry run)\n' "$*"
  return 0
}

usage() {
  cat <<'EOF'
Usage: scripts/release.sh <version> [--beta] [--dry-run] [--skip-github] [--resume]

  <version>      release version, e.g. 1.6.0, or 1.6.0-beta for a beta (must equal
                 MARKETING_VERSION in project.yml)
  --beta         publish a beta build to appcast-beta.xml only, which the Beta Channel
                 toggle reads; no legacy Gist mirror, and a prerelease on GitHub. Needs a
                 -beta version, and a -beta version needs it. A beta takes a version number
                 of its own, so the official release that follows takes the next one
                 (beta 2.0.5-beta, then official 2.0.6). Without it the release is official
                 and goes to appcast.xml and appcast-beta.xml alike
  --dry-run      build, sign and package everything and print what would be published;
                 the feeds are restored afterwards; no commit, tag, push, Gist or GitHub
                 changes; any branch is allowed
  --skip-github  publish the public release and feeds, but skip the release entry in the
                 private source repo
  --resume       finish a release whose appcast commit is HEAD: push, publish the feeds and
                 the source release, without rebuilding or re-uploading the DMG; with
                 --dry-run it only prints what it would do
EOF
}

VERSION=""
BETA=0
DRY_RUN=0
SKIP_GITHUB=0
RESUME=0
for arg in "$@"; do
  case "$arg" in
    --beta) BETA=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --skip-github) SKIP_GITHUB=1 ;;
    --resume) RESUME=1 ;;
    -h|--help) usage; exit 0 ;;
    -*) die "unknown option: $arg (see --help)" ;;
    *) [ -z "$VERSION" ] || die "more than one version given"; VERSION="$arg" ;;
  esac
done
[ -n "$VERSION" ] || { usage >&2; exit 1; }
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-beta)?$ ]] \
  || die "version must look like 1.6.0 or 1.6.0-beta, got: $VERSION"

# Sparkle orders updates by sparkle:version, and its comparator stops at the
# first dash, so 2.0.5-beta would compare equal to 2.0.5 and neither a beta to
# beta update nor an official release replacing a beta would ever fire. The
# suffix is therefore for people to read only: the feed and the build number
# carry the bare number, and the display strings carry the suffix.
SPARKLE_VERSION="${VERSION%-beta}"

# An official release goes to both feeds: the beta feed carries official releases
# too, so a user who turned the Beta Channel toggle on keeps receiving them. A beta
# writes the beta feed only and leaves the official one alone. The legacy Gist is
# read by builds up to 1.6.2, which have no Beta Channel toggle, so a beta must
# never reach it.
if [ "$BETA" = 1 ]; then
  case "$VERSION" in
    *-beta) ;;
    *) die "--beta needs a -beta version, e.g. 2.0.5-beta" ;;
  esac
  APPCAST="$BETA_APPCAST"
  FEEDS=("$BETA_APPCAST")
  FEED_URLS=("$BETA_FEED_URL")
  RELEASE_FLAGS=(--prerelease)
else
  case "$VERSION" in
    *-beta) die "$VERSION is a beta; pass --beta so it goes to the beta feed" ;;
  esac
  FEEDS=("$APPCAST" "$BETA_APPCAST")
  FEED_URLS=("$FEED_URL" "$BETA_FEED_URL")
  RELEASE_FLAGS=(--latest)
fi

# The feed files this release writes, as names, for messages.
feed_names() {
  local feed out=""
  for feed in "${FEEDS[@]}"; do
    out="${out:+$out and }$(basename "$feed")"
  done
  printf '%s' "$out"
}

# The newest sparkle:version in feed $1, or nothing when it carries no item.
newest_build() {
  sed -nE 's/.*<sparkle:version>([^<]+)<\/sparkle:version>.*/\1/p' "$1" | sort -V | tail -1
}

REL="$RELEASE_ROOT/$VERSION"
APP="$REL/stage/Agent Duck.app"
# The version is in the file name, so a folder of downloaded DMGs says which
# build each one is without opening it.
DMG="$REL/Agent-Duck-$VERSION.dmg"
# Sparkle downloads the same DMG people install by hand, from the public repo.
DMG_URL="https://github.com/$PUBLIC_REPO/releases/download/v$VERSION/Agent-Duck-$VERSION.dmg"
ITEM="$REL/appcast-item.xml"
SIG=""
LEN=""

TMP="$(mktemp -d)"
APPCAST_PENDING=0
BUILD_PENDING=0
cleanup() {
  local status=$? feed backup
  # A die() inside this trap re-enters EXIT under set -e; run the body once.
  if [ -n "${IN_CLEANUP:-}" ]; then exit "$status"; fi
  IN_CLEANUP=1
  # Until the appcast commit lands, every feed is restored to its original bytes.
  if [ "$APPCAST_PENDING" = 1 ]; then
    for feed in "${FEEDS[@]}"; do
      backup="$TMP/$(basename "$feed").orig"
      [ -f "$backup" ] || continue
      cp "$backup" "$feed"
      echo "$(basename "$feed") restored to its original content" >&2
    done
  fi
  # A build that never reached a verified public DMG leaves half-written
  # artifacts behind; remove them so a retry cannot mistake them for a
  # complete release. Dry runs keep them, as before.
  if [ "$BUILD_PENDING" = 1 ] && [ "$DRY_RUN" != 1 ]; then
    rm -rf "$REL" "$DD"
  fi
  rm -rf "$TMP"
  exit "$status"
}
trap cleanup EXIT

# The section for $VERSION from a changelog file (default: the English one).
changelog_section() {
  awk -v v="$VERSION" '
    /^## / { inside = ($2 == v); next }
    inside { print }
  ' "${1:-$ROOT/CHANGELOG.md}"
}

# Sparkle shows the description as HTML: headings, bullet lists and paragraphs.
changelog_html() {
  changelog_section "${1:-$ROOT/CHANGELOG.md}" \
  | sed -E \
      -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' \
      -e 's/\*\*([^*]+)\*\*/<strong>\1<\/strong>/g' \
      -e 's/`([^`]+)`/<code>\1<\/code>/g' \
      -e 's/\[([^]]+)\]\(([^)]+)\)/<a href="\2">\1<\/a>/g' \
  | awk '
    function close_list() { if (inlist) { print "</ul>"; inlist = 0 } }
    /^###[[:space:]]/ { close_list(); sub(/^###[[:space:]]+/, ""); print "<h3>" $0 "</h3>"; next }
    /^[[:space:]]*-[[:space:]]/ {
      sub(/^[[:space:]]*-[[:space:]]+/, "")
      if (!inlist) { print "<ul>"; inlist = 1 }
      print "<li>" $0 "</li>"; next
    }
    /^[[:space:]]*$/ { next }
    { close_list(); print "<p>" $0 "</p>" }
    END { close_list() }
  '
}

# Read-only GitHub checks: push access to the public releases repo, and for an official
# release read access to the legacy Gist and the gist scope on the active gh account,
# which the Gist is written through. A beta never writes the Gist, so it is not asked
# for the scope.
check_github_access() {
  local push scopes
  push="$(gh api "repos/$PUBLIC_REPO" --jq .permissions.push 2>/dev/null)" \
    || die "could not read $PUBLIC_REPO on GitHub (check gh auth and the network)"
  [ "$push" = true ] || die "the active gh account has no push access to $PUBLIC_REPO"
  if [ "$BETA" = 1 ]; then
    echo "github: push access to $PUBLIC_REPO (a beta leaves the legacy Gist alone)"
    return 0
  fi
  gh api "gists/$LEGACY_GIST_ID" --jq .id >/dev/null 2>&1 \
    || die "could not read the legacy Gist $LEGACY_GIST_ID with the active gh account"
  scopes="$(gh auth status --active 2>&1 | sed -n 's/.*Token scopes: //p' | tr -d "'" | tr ',' '\n' \
    | sed 's/^ *//; s/ *$//')"
  grep -qx gist <<<"$scopes" || die "the active gh token lacks the gist scope (fix: gh auth refresh -s gist)"
  echo "github: push access to $PUBLIC_REPO, gist access ok"
}

# A real run publishes origin/main as it is. Resume may start one commit ahead of it,
# because the appcast commit is the one the earlier run did not push.
check_origin_main() {
  git fetch --quiet origin || die "git fetch origin failed"
  local head origin
  head="$(git rev-parse HEAD)"
  origin="$(git rev-parse origin/main)"
  if [ "$head" = "$origin" ]; then return 0; fi
  if [ "$RESUME" = 1 ] && [ "$(git rev-parse HEAD~1 2>/dev/null)" = "$origin" ]; then return 0; fi
  die "HEAD ($(git rev-parse --short HEAD)) is not origin/main ($(git rev-parse --short origin/main)); push or pull first"
}

# True when HEAD is the appcast commit of $VERSION, and the tag is absent or on it.
resume_state() {
  [ "$(git log -1 --format=%s)" = "chore(release): publish $VERSION appcast" ] || return 1
  git rev-parse -q --verify "refs/tags/v$VERSION" >/dev/null || return 0
  [ "$(git rev-list -n 1 "v$VERSION")" = "$(git rev-parse HEAD)" ]
}

# The EdDSA signature that the committed appcast item for $VERSION carries.
committed_signature() {
  awk -v v="$VERSION" '
    /<sparkle:shortVersionString>/ {
      inside = index($0, "<sparkle:shortVersionString>" v "</sparkle:shortVersionString>") > 0
    }
    inside && match($0, /sparkle:edSignature="[^"]+"/) {
      signature = substr($0, RSTART, RLENGTH)
      sub(/^sparkle:edSignature="/, "", signature)
      sub(/"$/, "", signature)
      print signature
      exit
    }
  ' "$APPCAST"
}

preflight() {
  step "1. Preflight"
  # A real release is never ad-hoc: an ad-hoc designated requirement is a cdhash,
  # which resets every user's privacy grants on each update. Dry runs may sign
  # ad-hoc so the build can be exercised; the designated-requirement check after
  # signing reports that case.
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
    | grep 'Apple Development' | head -1 | grep -oE '[A-F0-9]{40}' || true)"
  if [ -n "$SIGN_IDENTITY" ]; then
    echo "signing identity: ${SIGN_IDENTITY:0:8}..."
  elif [ "$DRY_RUN" = 1 ]; then
    SIGN_IDENTITY="-"
    warn "no Apple Development certificate found; the dry run signs ad-hoc, a real release would stop here"
  else
    die "no Apple Development certificate in the keychain; releases are never ad-hoc (install the certificate, or use --dry-run)"
  fi

  local tool
  for tool in git gh xcodegen xcodebuild xmllint codesign ditto lipo otool swift curl python3 hdiutil; do
    command -v "$tool" >/dev/null 2>&1 || die "missing tool: $tool"
  done
  # The DMG release is created on the public repo on every run, --skip-github or not.
  gh auth status >/dev/null 2>&1 || die "gh is not authenticated (run: gh auth login)"
  check_github_access
  [ -f "$KEY_FILE" ] || die "missing $KEY_FILE (Sparkle EdDSA private key)"
  local key_mode
  key_mode="$(stat -f %Lp "$KEY_FILE")"
  case "$key_mode" in
    600|400) ;;
    *) die "$KEY_FILE has mode $key_mode; it must be 600 or stricter (fix: chmod 600 \"$KEY_FILE\")" ;;
  esac

  # verify_appcast only greps the feed for the signature string, so a key file
  # that does not match SUPublicEDKey still produces a release the script calls
  # "Released" while every client rejects it. Deriving the public key from the
  # private one and comparing it with the value baked into the app is the only
  # check that catches that, and there is no way back: users on the old build
  # would simply stop receiving updates. Only public keys are printed.
  step "Signing key matches SUPublicEDKey"
  local derived declared
  derived="$(swift - "$KEY_FILE" <<'SWIFT'
import CryptoKit
import Foundation
let path = CommandLine.arguments[1]
let b64 = try String(contentsOfFile: path, encoding: .utf8)
    .trimmingCharacters(in: .whitespacesAndNewlines)
guard let seed = Data(base64Encoded: b64), seed.count == 32 else {
    FileHandle.standardError.write(Data("key is not a base64 Ed25519 seed\n".utf8)); exit(1)
}
let key = try Curve25519.Signing.PrivateKey(rawRepresentation: seed)
print(key.publicKey.rawRepresentation.base64EncodedString())
SWIFT
)" || die "could not derive the public key from $KEY_FILE"
  declared="$(sed -nE 's/^[[:space:]]*SUPublicEDKey:[[:space:]]*"([^"]+)".*/\1/p' "$ROOT/project.yml" | head -1)"
  [ -n "$declared" ] || die "SUPublicEDKey not found in project.yml"
  [ "$derived" = "$declared" ] \
    || die "$KEY_FILE does not match SUPublicEDKey (derived $derived, declared $declared); every client would reject this release"
  echo "ok: the private key derives the SUPublicEDKey in project.yml"

  local project_version
  project_version="$(sed -nE 's/^[[:space:]]*MARKETING_VERSION:[[:space:]]*"?([^"]+)"?.*/\1/p' "$ROOT/project.yml" | head -1)"
  [ "$project_version" = "$VERSION" ] \
    || die "project.yml MARKETING_VERSION is '$project_version', not $VERSION"

  python3 -I "$ROOT/scripts/gen-copy.py" --check \
    || die "copy tables are stale: run python3 -I scripts/gen-copy.py, then commit the result"

  # The tests only ran when someone remembered to type the command, so a release
  # could ship a broken build with every other check green. This runs them on the
  # dry-run path too, because a dry run is what people run before the real thing.
  # SKIP_TESTS exists for scripts/test.sh, which runs the suite itself and then
  # runs a dry run: without it the suite would run twice for one command.
  if [ "${SKIP_TESTS:-0}" = 1 ]; then
    warn "SKIP_TESTS=1: not running the test suite here"
  else
    step "Tests"
    mkdir -p "$REL"
    # Same testhost rule as scripts/test.sh: while an installed Agent Duck is
    # running, the test host must build under the testhost bundle id, or
    # xcodebuild attaches to the running app and the suite runs in that app's
    # locale (a vi app makes the English-string assertions fail).
    local testhost_arg=""
    local installed_app
    installed_app="$(find /Applications "$HOME/Applications" -maxdepth 1 -name 'Agent Duck.app' -type d 2>/dev/null | head -1 || true)"
    if [ -n "$installed_app" ]; then
      testhost_arg="PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost"
      # Same pin as scripts/test.sh: the test host's own defaults domain must
      # say English or the suite's English-string assertions fail under a vi app.
      defaults write com.smithwinter.agentduck.testhost AppleLanguages -array en
    fi
    xcodebuild test -project "$ROOT/Vibeduck.xcodeproj" -scheme Vibeduck \
      -destination 'platform=macOS' -derivedDataPath "$DD" $testhost_arg \
      >"$REL/xcodebuild-test.log" 2>&1 \
      || { grep -E 'error:|failed|\*\* TEST' "$REL/xcodebuild-test.log" | tail -20 >&2; die "tests failed"; }
    echo "ok: the test suite passed"
  fi

  local branch
  branch="$(git rev-parse --abbrev-ref HEAD)"
  if [ "$DRY_RUN" = 0 ] && [ "$branch" != main ]; then
    die "release from main (current branch: $branch); a dry run may use any branch"
  fi
  if [ "$DRY_RUN" = 0 ]; then
    check_origin_main
  fi

  if [ -n "$(git status --porcelain)" ]; then
    if [ "$DRY_RUN" = 1 ]; then
      warn "working tree is not clean (continuing, this is a dry run)"
      git status --short >&2
    else
      die "working tree is not clean: commit or stash your changes first"
    fi
  fi

  local feed newest
  if [ "$RESUME" = 1 ]; then
    resume_state || die "--resume needs HEAD to be the 'chore(release): publish $VERSION appcast' commit, with tag v$VERSION absent or on it"
    for feed in "${FEEDS[@]}"; do
      grep -qF "<sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>" "$feed" \
        || die "$(basename "$feed") has no item for $VERSION, so there is nothing to resume"
    done
  else
    # A published item is never replaced: users on that version would not receive a rebuild.
    for feed in "${FEEDS[@]}"; do
      grep -qF "<sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>" "$feed" || continue
      if resume_state; then
        die "$(basename "$feed") already has an item for $VERSION and its commit is HEAD; finish that release with --resume"
      fi
      die "$(basename "$feed") already has an item for $VERSION; bump MARKETING_VERSION to ship a new build"
    done

    # Sparkle orders updates by sparkle:version and never installs an older build,
    # so the build number has to be newer than everything the feeds already carry.
    # An official release that reused the number of the beta before it would never
    # reach the beta users it is meant to replace. A resumed release is already in
    # the feeds, so it is only checked here, before its item is written.
    for feed in "${FEEDS[@]}"; do
      newest="$(newest_build "$feed")"
      [ -n "$newest" ] || continue
      version_gt "$SPARKLE_VERSION" "$newest" \
        || die "$(basename "$feed") already carries build $newest, so $VERSION would not be offered; a beta takes a version number of its own and the official release takes the next one"
    done
  fi

  # Every app mode and language ships its own notes, so each file must cover the version.
  local notes_file
  for notes_file in CHANGELOG.md CHANGELOG.vi.md CHANGELOG.agent.md CHANGELOG.agent.vi.md; do
    awk -v v="$VERSION" '/^## / { if ($2 == v) found = 1 } END { exit !found }' "$ROOT/$notes_file" \
      || die "$notes_file has no '## $VERSION' section (all changelogs must cover the same versions)"
  done
  [ -n "$(changelog_section | tr -d '[:space:]')" ] || die "CHANGELOG.md section for $VERSION is empty"

  if git rev-parse -q --verify "refs/tags/v$VERSION" >/dev/null; then
    if [ "$(git rev-list -n 1 "v$VERSION")" != "$(git rev-parse HEAD)" ]; then
      if [ "$DRY_RUN" = 1 ]; then
        warn "tag v$VERSION already exists at another commit (a real release would stop here)"
      else
        die "tag v$VERSION already exists at another commit; refusing to move it"
      fi
    fi
  fi
  echo "ok: version $VERSION, branch main, changelog section present"
}

# True when dotted version $1 is newer than $2. Compares number by number, so 13.5
# and 13.5.0 are equal.
version_gt() {
  awk -v a="$1" -v b="$2" 'BEGIN {
    na = split(a, x, "."); nb = split(b, y, ".")
    for (i = 1; i <= (na > nb ? na : nb); i++) {
      xi = (i <= na ? x[i] : 0) + 0; yi = (i <= nb ? y[i] : 0) + 0
      if (xi != yi) exit (xi > yi ? 0 : 1)
    }
    exit 1
  }'
}

# True when the app's designated requirement names an Apple anchor, which means a
# certificate signed it. The ad-hoc form is "designated => cdhash H\"...\"" with no anchor.
has_anchored_requirement() {
  local designated
  designated="$(codesign -d -r- "$1" 2>&1 | grep 'designated =>' || true)"
  [[ "$designated" == *"anchor apple"* ]]
}

# Mounts the DMG read-only and checks the app at its root: a valid signature, the
# release version and a certificate-anchored designated requirement (a dry run may
# be ad-hoc). The image is detached before anything is uploaded.
verify_dmg() {
  step "3b. Verify the DMG contents"
  local mount="$TMP/dmg-mount" status=0
  mkdir -p "$mount"
  hdiutil attach -nobrowse -readonly -noautoopen -mountpoint "$mount" "$DMG" >"$TMP/hdiutil.log" 2>&1 \
    || { tail -5 "$TMP/hdiutil.log" >&2; die "could not mount $DMG read-only"; }
  check_mounted_app "$mount/Agent Duck.app" || status=$?
  if ! hdiutil detach -quiet "$mount" >/dev/null 2>&1; then
    hdiutil detach -force -quiet "$mount" >/dev/null 2>&1 \
      || die "could not detach $mount; detach it by hand before retrying"
  fi
  [ "$status" = 0 ] || die "the app inside $DMG failed verification"
  echo "dmg contents: signed, version $VERSION"
}

# Fails unless the app carries a universal vibeduck-engine that runs. There is no
# pinned version to compare against: the binary is the engine, so a successful
# probe is the proof that it was built and bundled.
check_native_engine() {
  local app="$1" archs
  local engine="$app/Contents/Resources/engine/vibeduck-engine"
  [ -f "$engine" ] \
    || { echo "the app has no engine at Contents/Resources/engine/vibeduck-engine" >&2; return 1; }
  [ -x "$engine" ] || { echo "the bundled engine is not executable" >&2; return 1; }
  archs="$(lipo -archs "$engine" 2>/dev/null)" \
    || { echo "could not read the architectures of the bundled engine" >&2; return 1; }
  [[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]] \
    || { echo "the bundled engine is not universal (archs: ${archs:-none})" >&2; return 1; }
  "$engine" --contract-version 1 --probe >/dev/null 2>&1 \
    || { echo "the bundled engine did not exit 0 from --contract-version 1 --probe" >&2; return 1; }
  echo "bundled engine: universal ($archs), probe ok"
}

check_mounted_app() {
  local app="$1" version
  [ -d "$app" ] || { echo "no Agent Duck.app at the root of the image" >&2; return 1; }
  codesign --verify --deep --strict "$app" 2>/dev/null \
    || { echo "codesign --verify --deep --strict failed for the app in the image" >&2; return 1; }
  version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")" \
    || return 1
  [ "$version" = "$VERSION" ] \
    || { echo "the app in the image is version $version, expected $VERSION" >&2; return 1; }
  check_native_engine "$app" || return 1
  if ! has_anchored_requirement "$app"; then
    if [ "$DRY_RUN" = 1 ]; then
      warn "the app in the image is ad-hoc signed; a real release would stop here"
    else
      echo "the app in the image has an ad-hoc designated requirement (cdhash only)" >&2
      return 1
    fi
  fi
}

sign_app() {
  local app="$1"
  local sparkle="$app/Contents/Frameworks/Sparkle.framework"
  local appex="$app/Contents/PlugIns/VibeduckExtension.appex"
  local widget="$app/Contents/PlugIns/VibeduckWidget.appex"
  xattr -cr "$app"
  local item
  for item in "$sparkle/Versions/B/XPCServices/"*.xpc "$sparkle/Versions/B/Updater.app" "$sparkle/Versions/B/Autoupdate"; do
    if [ -e "$item" ]; then
      codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$item"
    fi
  done
  codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$sparkle"
  codesign --force --sign "$SIGN_IDENTITY" --timestamp=none --options runtime \
    --entitlements "$ROOT/Extension/VibeduckExtension.entitlements" "$appex"
  # The widget ships inside the app, and the app's signature covers it only when
  # the appex is signed first: an unsigned nested bundle fails --verify --strict.
  codesign --force --sign "$SIGN_IDENTITY" --timestamp=none --options runtime \
    --entitlements "$ROOT/Widget/VibeduckWidget.entitlements" "$widget"
  codesign --force --sign "$SIGN_IDENTITY" --timestamp=none --options runtime \
    --entitlements "$ROOT/Vibeduck.entitlements" "$app"
  codesign --verify --deep --strict "$app"
  echo "verify: ok"

  # The hardened runtime is a release requirement, and a build that quietly lost
  # the flag would still verify, so read it back instead of trusting the command
  # above.
  local runtime_flags
  runtime_flags="$(codesign -d --verbose=2 "$app" 2>&1 | grep -o 'flags=0x[0-9a-f]*([^)]*)' || true)"
  [[ "$runtime_flags" == *runtime* ]] \
    || die "app is not signed with the hardened runtime (flags: ${runtime_flags:-none})"
  echo "hardened runtime: $runtime_flags"

  if has_anchored_requirement "$app"; then
    echo "designated requirement: certificate-anchored"
  elif [ "$DRY_RUN" = 1 ]; then
    warn "designated requirement is ad-hoc (cdhash); a real release would stop here"
  else
    die "signed app has an ad-hoc designated requirement (cdhash only); refusing to publish it"
  fi

  local archs version build entitlements
  archs="$(lipo -archs "$app/Contents/MacOS/Agent Duck")"
  [[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]] || die "app is not universal (archs: $archs)"
  version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
  [ "$version" = "$VERSION" ] || die "bundle version is $version, expected $VERSION"
  # Sparkle compares this one, so it must be the bare number the feed carries.
  build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist")"
  [ "$build" = "$SPARKLE_VERSION" ] \
    || die "bundle build number is $build, expected $SPARKLE_VERSION (CURRENT_PROJECT_VERSION in project.yml)"
  check_native_engine "$app" || die "the built app does not carry a runnable engine"
  MIN_OS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$app/Contents/Info.plist")"
  entitlements="$(codesign -d --entitlements :- "$appex" 2>/dev/null || true)"
  [[ "$entitlements" == *app-sandbox* ]] || die "Safari extension lost its sandbox entitlement"
  # The widget reads the last conversion from its own container, which the sandbox
  # is what grants. A build that lost the entitlement would show nothing at all.
  entitlements="$(codesign -d --entitlements :- "$widget" 2>/dev/null || true)"
  [[ "$entitlements" == *app-sandbox* ]] || die "widget lost its sandbox entitlement"
  echo "archs: $archs"
  echo "version: $version"
  echo "minimum macOS: $MIN_OS"
  echo "engine: $(stat -f%z "$app/Contents/Resources/engine/vibeduck-engine") bytes"
}

build_app() {
  step "2. Build and sign Agent Duck $VERSION"
  rm -rf "$REL" "$DD"
  BUILD_PENDING=1
  mkdir -p "$REL/stage"

  # The engine folder must exist before XcodeGen adds it to the project; the
  # "Build Engine" pre-build script empties and refills it during the build.
  mkdir -p "$ROOT/Resources/engine"
  xcodegen generate >/dev/null
  # The source Info.plist keeps CFBundleShortVersionString as the literal
  # $(MARKETING_VERSION) and the build resolves it, so the file itself can only
  # ever show that literal or the version: anything else is a hardcoded drift.
  # The resolved value is checked again on the built app in check_mounted_app.
  local plist_version
  plist_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Info.plist" 2>/dev/null || true)"
  case "$plist_version" in
    "$VERSION"|'$(MARKETING_VERSION)') ;;
    *) die "Info.plist has CFBundleShortVersionString '${plist_version:-none}', expected '$VERSION' or \$(MARKETING_VERSION); check MARKETING_VERSION in project.yml" ;;
  esac
  # Fresh derived data: the repo's cache points at a stale path and fails.
  xcodebuild -project Vibeduck.xcodeproj -scheme Vibeduck -configuration Release \
    -derivedDataPath "$DD" -destination 'generic/platform=macOS' \
    CODE_SIGNING_ALLOWED=NO build >"$REL/xcodebuild.log" 2>&1 \
    || { grep -E 'error:' "$REL/xcodebuild.log" | tail -20 >&2; die "xcodebuild failed (full log: $REL/xcodebuild.log)"; }
  local built="$DD/Build/Products/Release/Agent Duck.app"
  [ -d "$built" ] || die "release app not found after build"
  echo "xcodebuild: BUILD SUCCEEDED"

  ditto "$built" "$APP"
  sign_app "$APP"

  step "3. Build DMG"
  "$ROOT/dmg/make-dmg.sh" "$APP" "$VERSION" >"$REL/make-dmg.log" 2>&1 \
    || { tail -20 "$REL/make-dmg.log" >&2; die "make-dmg.sh failed (full log: $REL/make-dmg.log)"; }
  cp "$ROOT/Agent-Duck-$VERSION.dmg" "$DMG"
  echo "dmg: $DMG ($(stat -f%z "$DMG") bytes)"
  verify_dmg
}

sign_dmg() {
  step "4. Sign the DMG for Sparkle"
  local sign_tool
  sign_tool="$(find "$DD/SourcePackages/artifacts" -name sign_update -type f -path '*Sparkle*' 2>/dev/null | head -1 || true)"
  [ -n "$sign_tool" ] && [ -x "$sign_tool" ] || die "Sparkle sign_update not found under $DD/SourcePackages"
  # The key goes in on stdin and is never printed. The signature is public.
  SIG="$("$sign_tool" -f - -p "$DMG" < "$KEY_FILE")" || die "sign_update failed"
  LEN="$(stat -f%z "$DMG")"
  echo "length: $LEN"
  echo "signature: $SIG"
}

# Writes feed $1 with the item in $2 placed before its newest item, into $3.
insert_appcast_item() {
  awk -v item="$2" '
    function place(   line) {
      if (placed) return
      while ((getline line < item) > 0) print line
      close(item)
      placed = 1
    }
    /^[[:space:]]*<item>/ { place() }
    /<\/channel>/ { place() }
    { print }
  ' "$1" >"$3"
}

write_appcast() {
  step "5. Generate appcast item and update $(feed_names)"
  local pubdate desc
  pubdate="$(date -R)"
  desc="$(changelog_html)"
  [ -n "$desc" ] || die "no release notes for $VERSION"
  # Sparkle picks the description whose xml:lang matches the app's language and
  # falls back to the untagged (English) one, so a Vietnamese app shows these.
  local desc_vi="" vi_block=""
  [ -f "$ROOT/CHANGELOG.vi.md" ] && desc_vi="$(changelog_html "$ROOT/CHANGELOG.vi.md")"
  if [ -n "$desc_vi" ]; then
    vi_block="            <description xml:lang=\"vi\"><![CDATA[
$desc_vi
            ]]></description>"
  fi

  cat >"$ITEM" <<EOF
        <item>
            <title>Version $VERSION</title>
            <pubDate>$pubdate</pubDate>
            <sparkle:version>$SPARKLE_VERSION</sparkle:version>
            <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>$MIN_OS</sparkle:minimumSystemVersion>
            <link>$DMG_URL</link>
            <sparkle:informationalUpdate>
                <sparkle:belowVersion>1.5.0</sparkle:belowVersion>
            </sparkle:informationalUpdate>
            <description xml:lang="en"><![CDATA[
$desc
            ]]></description>
$vi_block
            <enclosure
                url="$DMG_URL"
                sparkle:edSignature="$SIG"
                length="$LEN"
                type="application/octet-stream" />
        </item>
EOF

  # The same item goes into every feed this release writes, so a beta user and an
  # official user are offered the same build. It is placed before the newest
  # existing item; preflight has already refused a version that is in a feed.
  local feed updated
  for feed in "${FEEDS[@]}"; do
    updated="$TMP/$(basename "$feed")"
    insert_appcast_item "$feed" "$ITEM" "$updated"
    xmllint --noout "$updated" || die "generated $(basename "$feed") is not well-formed"
    grep -qF "$DMG_URL" "$updated" || die "$(basename "$feed") does not contain the DMG URL"
    cp "$feed" "$TMP/$(basename "$feed").orig"
    cp "$updated" "$feed"
  done
  APPCAST_PENDING=1
  echo "appcast item written: $ITEM"
}

tag_release() {
  if dry_run_skip "tag v$VERSION at $(git rev-parse --short HEAD)"; then return 0; fi
  if git rev-parse -q --verify "refs/tags/v$VERSION" >/dev/null; then
    [ "$(git rev-list -n 1 "v$VERSION")" = "$(git rev-parse HEAD)" ] \
      || die "tag v$VERSION exists at another commit; refusing to move it"
    echo "tag v$VERSION already at HEAD"
  else
    git tag -a "v$VERSION" -m "Agent Duck $VERSION"
    echo "tagged v$VERSION at $(git rev-parse --short HEAD)"
  fi
}

verify_retry() {
  local i
  for i in 1 2 3 4 5 6; do
    if "$@"; then return 0; fi
    [ "$i" -lt 6 ] && sleep 10
  done
  return 1
}

# True when the public download serves the DMG this release published. The local copy
# is compared byte for byte when it is still there; a resumed run may have lost it, and
# then the download only has to be a readable disk image.
verify_dmg_download() {
  local got="$TMP/downloaded.dmg" code
  code="$(curl -sL --max-time 900 -o "$got" -w '%{http_code}' "$DMG_URL?t=$(date +%s)")" || return 1
  [ "$code" = 200 ] || return 1
  if [ -f "$DMG" ]; then
    cmp -s "$got" "$DMG"
  else
    hdiutil imageinfo "$got" >/dev/null 2>&1
  fi
}

verify_appcast() {
  local live="$TMP/live-appcast.xml"
  curl -sL --max-time 60 -o "$live" "$1?t=$(date +%s)" || return 1
  grep -qF "<title>Version $VERSION</title>" "$live" && grep -qF "$SIG" "$live"
}

dry_run_summary() {
  step "Dry run: nothing published"
  echo "would tag:       v$VERSION (not created in a dry run)"
  echo "would push:      main and tag v$VERSION"
  echo "would publish:   $DMG_URL"
  local url
  for url in "${FEED_URLS[@]}"; do
    echo "feed:            $url"
  done
  if [ "$BETA" = 1 ]; then
    echo "legacy feed:     left alone (beta)"
  else
    echo "legacy feed:     $LEGACY_FEED_URL"
  fi
  echo "would release:   v$VERSION on $PUBLIC_REPO with $DMG, then v$VERSION on $REPO"
  echo "artifacts:       $DMG"
  echo "appcast item:    $ITEM"
  echo "restored on exit: $(feed_names)"
}

# The release notes for a GitHub release: English, then Vietnamese when present.
write_release_notes() {
  local notes="$1"
  changelog_section >"$notes"
  if [ -f "$ROOT/CHANGELOG.vi.md" ] && [ -n "$(changelog_section "$ROOT/CHANGELOG.vi.md" | tr -d '[:space:]')" ]; then
    { printf '\n---\n\n### Tiếng Việt\n\n'; changelog_section "$ROOT/CHANGELOG.vi.md"; } >>"$notes"
  fi
}

# True when repo $1 already has the release for tag $2. Any other gh failure stops
# the run rather than being read as "no release".
release_exists() {
  local repo="$1" tag="$2" out
  if out="$(gh release view "$tag" -R "$repo" --json tagName 2>&1)"; then
    return 0
  fi
  if [[ "$out" == *"release not found"* ]]; then
    return 1
  fi
  die "could not query release $tag on $repo: $out"
}

# Creates the DMG release on the public repo, or replaces the DMG of a release an
# earlier run left behind, then checks the public download. No feed points at the
# release yet, so a failure here leaves nothing users can reach.
publish_dmg() {
  step "6. Publish the DMG as a release of $PUBLIC_REPO"
  if dry_run_skip "create release v$VERSION on $PUBLIC_REPO with $DMG"; then return 0; fi
  local notes="$TMP/release-notes.md"
  write_release_notes "$notes"
  if release_exists "$PUBLIC_REPO" "v$VERSION"; then
    warn "release v$VERSION already exists on $PUBLIC_REPO (left by an earlier run); replacing its DMG"
    gh release upload "v$VERSION" -R "$PUBLIC_REPO" "$DMG" --clobber
    gh release edit "v$VERSION" -R "$PUBLIC_REPO" --title "Agent Duck $VERSION" --notes-file "$notes" "${RELEASE_FLAGS[@]}"
  else
    gh release create "v$VERSION" -R "$PUBLIC_REPO" "$DMG" --target main \
      --title "Agent Duck $VERSION" --notes-file "$notes" "${RELEASE_FLAGS[@]}"
  fi
  verify_retry verify_dmg_download \
    || die "RELEASE VERIFICATION FAILED: $DMG_URL does not serve $DMG. No feed points at it yet."
  echo "dmg: 200 and identical to $DMG"
  # The DMG is public and verified, so the local artifacts now form a complete
  # release; a later failure must not delete them (resume relies on them).
  BUILD_PENDING=0
}

# Commits the feeds, tags that commit and pushes both to the source repo. The tag
# sits on the appcast commit, which is what --resume recognises.
publish_source() {
  step "7. Commit appcast, tag, push the source repo"
  if dry_run_skip "commit $(feed_names) and tag v$VERSION"; then return 0; fi
  local feed names=()
  for feed in "${FEEDS[@]}"; do
    names+=("$(basename "$feed")")
  done
  git commit -q -m "chore(release): publish $VERSION appcast" -- "${names[@]}"
  APPCAST_PENDING=0
  tag_release
  push_source
}

push_source() {
  if dry_run_skip "push main and tag v$VERSION to origin"; then return 0; fi
  git push origin main
  git push origin "refs/tags/v$VERSION"
}

# Pushes the feeds to the public repo, mirrors the official one to the legacy Gist
# and checks every feed without credentials. An official release goes to both
# feeds, so a beta user receives it without switching the toggle off. A beta goes
# to the beta feed only and skips the Gist: builds up to 1.6.2 read it and have no
# Beta Channel toggle.
publish_feeds() {
  local feed feed_name
  if [ "$BETA" = 1 ]; then
    step "8. Publish $(feed_names) to $PUBLIC_REPO"
  else
    step "8. Publish $(feed_names) to $PUBLIC_REPO and the legacy Gist feed"
  fi
  if dry_run_skip "push $(feed_names) to $PUBLIC_REPO"; then return 0; fi
  # The feeds about to be pushed point at $DMG_URL; re-check the download so a
  # DMG that vanished since publish_dmg cannot leave clients with a dead link.
  verify_retry verify_dmg_download \
    || die "RELEASE VERIFICATION FAILED: $DMG_URL no longer serves $DMG; feeds not published."
  local pub="$RELEASE_ROOT/public-repo"
  mkdir -p "$RELEASE_ROOT"
  rm -rf "$pub"
  git clone -q "$PUBLIC_GIT" "$pub"
  for feed in "${FEEDS[@]}"; do
    feed_name="$(basename "$feed")"
    cp "$feed" "$pub/$feed_name"
    git -C "$pub" add "$feed_name"
  done
  if git -C "$pub" diff --cached --quiet; then
    echo "public appcast already up to date"
  else
    git -C "$pub" commit -q -m "Agent Duck $VERSION"
    git -C "$pub" push -q
    echo "public appcast pushed"
  fi
  if [ "$BETA" = 1 ]; then
    echo "legacy Gist appcast left alone (beta)"
  else
    python3 -I -c 'import json,sys; json.dump({"files":{"appcast.xml":{"content":open(sys.argv[1]).read()}}}, open(sys.argv[2],"w"))' \
      "$APPCAST" "$TMP/legacy-patch.json"
    gh api -X PATCH "gists/$LEGACY_GIST_ID" --input "$TMP/legacy-patch.json" >/dev/null
    echo "legacy Gist appcast updated"
  fi

  step "9. Verify the feeds (no credentials)"
  # raw.githubusercontent.com caches for up to five minutes.
  local i url ok
  for i in $(seq 1 40); do
    ok=1
    for url in "${FEED_URLS[@]}"; do
      verify_appcast "$url" || { ok=0; break; }
    done
    [ "$ok" = 1 ] && break
    sleep 15
  done
  for url in "${FEED_URLS[@]}"; do
    verify_appcast "$url" \
      || die "RELEASE VERIFICATION FAILED: $url does not list $VERSION with this signature yet."
    echo "feed: $url lists $VERSION"
  done
  if [ "$BETA" = 1 ]; then
    return
  fi
  verify_retry verify_appcast "$LEGACY_FEED_URL" \
    || die "RELEASE VERIFICATION FAILED: $LEGACY_FEED_URL does not list $VERSION with this signature."
  echo "legacy feed: lists $VERSION"
}

publish() {
  local changed expected feed
  changed="$(git status --porcelain | sed -E 's/^ M //' | sort)"
  expected="$(for feed in "${FEEDS[@]}"; do basename "$feed"; done | sort)"
  [ "$changed" = "$expected" ] \
    || die "unexpected changes in the working tree after the build; refusing to publish"
  publish_dmg
  publish_source
  publish_feeds
  source_release
}

# Finishes a release whose appcast commit exists: the commit and the DMG are from the
# earlier run, so only the pushes, the feeds and the source release remain. Each step
# repeats safely. The public download is checked again first, because the committed
# feed already points at it: a release deleted between the two runs would leave every
# client with an update it cannot fetch.
publish_resume() {
  step "Resume: finishing the release of $VERSION"
  [ -z "$(git status --porcelain)" ] || die "uncommitted changes; --resume needs a clean tree"
  SIG="$(committed_signature)"
  [[ "$SIG" =~ ^[A-Za-z0-9+/=]+$ ]] || die "the appcast item for $VERSION has no usable edSignature"
  if [ "$DRY_RUN" = 1 ]; then
    echo "would check that $DMG_URL still serves the DMG (dry run)"
  else
    verify_retry verify_dmg_download \
      || die "RELEASE VERIFICATION FAILED: $DMG_URL does not serve the DMG the appcast points at."
    echo "dmg: 200 and verified"
  fi
  tag_release
  push_source
  publish_feeds
  source_release
}

# Creates the source repo release, or brings an existing one up to date. Its DMG asset
# is replaced when the local DMG is present.
source_release() {
  if [ "$SKIP_GITHUB" = 1 ]; then
    echo "source repo release skipped (--skip-github)"
    return
  fi
  step "10. Create the source repo release v$VERSION"
  if dry_run_skip "create release v$VERSION on $REPO"; then return 0; fi
  local notes="$TMP/release-notes.md"
  write_release_notes "$notes"
  if release_exists "$REPO" "v$VERSION"; then
    warn "release v$VERSION already exists on $REPO (left by an earlier run); updating it"
    if [ -f "$DMG" ]; then
      gh release upload "v$VERSION" -R "$REPO" "$DMG" --clobber
    else
      warn "local DMG $DMG is absent; the release keeps the asset from the earlier run"
    fi
    gh release edit "v$VERSION" -R "$REPO" --title "Agent Duck $VERSION" --notes-file "$notes" "${RELEASE_FLAGS[@]}"
  else
    [ -f "$DMG" ] || die "release v$VERSION is missing on $REPO and the local DMG $DMG is gone; run the full release"
    gh release create "v$VERSION" -R "$REPO" "$DMG" \
      --title "Agent Duck $VERSION" --notes-file "$notes" "${RELEASE_FLAGS[@]}"
  fi
}

preflight
if [ "$RESUME" = 1 ]; then
  publish_resume
  if [ "$DRY_RUN" = 1 ]; then
    step "Dry run: nothing published"
  else
    step "Released Agent Duck $VERSION"
  fi
  exit 0
fi

build_app
sign_dmg
write_appcast

if [ "$DRY_RUN" = 1 ]; then
  dry_run_summary
  exit 0
fi

publish
step "Released Agent Duck $VERSION"
