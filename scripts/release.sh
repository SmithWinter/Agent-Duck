#!/bin/bash
# Release Vibeduck <version>: build and sign the app and DMG, build the Sparkle
# update package, publish the package and appcast to the public Gist, check the
# public download without credentials, then create the GitHub release.
#
# Usage: scripts/release.sh <version> [--dry-run] [--skip-github]
#   --dry-run      build, sign and package everything and print what would be
#                  published. No commit, tag, push, Gist or GitHub changes.
#   --skip-github  publish the Gist and tag, but skip the GitHub release.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
export TZ=Asia/Saigon

REPO="SmithWinter/Vibeduck"
GIST_ID="a1feb9c09b5c4ef563fed202b451f00f"
GIST_GIT="https://gist.github.com/$GIST_ID.git"
GIST_RAW="https://gist.githubusercontent.com/SmithWinter/$GIST_ID/raw"
KEY_FILE="$ROOT/sparkle-private-key.txt"
APPCAST="$ROOT/appcast.xml"
RELEASE_ROOT="$ROOT/.release"
DD="$RELEASE_ROOT/dd"

step() { printf '\n==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: scripts/release.sh <version> [--dry-run] [--skip-github]

  <version>      release version, e.g. 1.6.0 (must equal MARKETING_VERSION in project.yml)
  --dry-run      build, sign and package everything and print what would be published;
                 appcast.xml is restored afterwards; no commit, tag, push, Gist or GitHub changes
  --skip-github  publish the Gist and tag, but skip the GitHub release
EOF
}

VERSION=""
DRY_RUN=0
SKIP_GITHUB=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --skip-github) SKIP_GITHUB=1 ;;
    -h|--help) usage; exit 0 ;;
    -*) die "unknown option: $arg (see --help)" ;;
    *) [ -z "$VERSION" ] || die "more than one version given"; VERSION="$arg" ;;
  esac
done
[ -n "$VERSION" ] || { usage >&2; exit 1; }
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version must look like 1.6.0, got: $VERSION"

REL="$RELEASE_ROOT/$VERSION"
APP="$REL/stage/Vibeduck.app"
PKG="$REL/Vibeduck-$VERSION.pkg"
DMG="$REL/Vibeduck.dmg"
PKG_URL="$GIST_RAW/Vibeduck-$VERSION.pkg"
ITEM="$REL/appcast-item.xml"
SIG=""
LEN=""

TMP="$(mktemp -d)"
APPCAST_BACKUP="$TMP/appcast.xml.orig"
APPCAST_PENDING=0
cleanup() {
  local status=$?
  # Until the appcast commit lands, appcast.xml is restored to its original bytes.
  if [ "$APPCAST_PENDING" = 1 ] && [ -f "$APPCAST_BACKUP" ]; then
    cp "$APPCAST_BACKUP" "$APPCAST"
    echo "appcast.xml restored to its original content" >&2
  fi
  rm -rf "$TMP"
  exit "$status"
}
trap cleanup EXIT

changelog_section() {
  awk -v v="$VERSION" '
    /^## / { inside = ($2 == v); next }
    inside { print }
  ' "$ROOT/CHANGELOG.md"
}

# Sparkle shows the description as HTML: headings, bullet lists and paragraphs.
changelog_html() {
  changelog_section \
  | sed -E \
      -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' \
      -e 's/\*\*([^*]+)\*\*/<strong>\1<\/strong>/g' \
      -e 's/`([^`]+)`/<code>\1<\/code>/g' \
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

preflight() {
  step "1. Preflight"
  local tool
  for tool in git xcodegen xcodebuild pkgbuild xmllint codesign ditto lipo swift curl; do
    command -v "$tool" >/dev/null 2>&1 || die "missing tool: $tool"
  done
  if [ "$SKIP_GITHUB" = 0 ]; then
    command -v gh >/dev/null 2>&1 || die "missing tool: gh (or pass --skip-github)"
    gh auth status >/dev/null 2>&1 || die "gh is not authenticated (run: gh auth login)"
  fi
  [ -f "$KEY_FILE" ] || die "missing $KEY_FILE (Sparkle EdDSA private key)"

  local project_version
  project_version="$(sed -nE 's/^[[:space:]]*MARKETING_VERSION:[[:space:]]*"?([^"]+)"?.*/\1/p' "$ROOT/project.yml" | head -1)"
  [ "$project_version" = "$VERSION" ] \
    || die "project.yml MARKETING_VERSION is '$project_version', not $VERSION"

  local branch
  branch="$(git rev-parse --abbrev-ref HEAD)"
  [ "$branch" = main ] || die "release from main (current branch: $branch)"

  if [ -n "$(git status --porcelain)" ]; then
    if [ "$DRY_RUN" = 1 ]; then
      warn "working tree is not clean (continuing, this is a dry run)"
      git status --short >&2
    else
      die "working tree is not clean: commit or stash your changes first"
    fi
  fi

  awk -v v="$VERSION" '/^## / { if ($2 == v) found = 1 } END { exit !found }' "$ROOT/CHANGELOG.md" \
    || die "CHANGELOG.md has no '## $VERSION' section"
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

sign_app() {
  local app="$1"
  local sparkle="$app/Contents/Frameworks/Sparkle.framework"
  local appex="$app/Contents/PlugIns/VibeduckExtension.appex"
  local identity
  identity="$(security find-identity -v -p codesigning 2>/dev/null | grep 'Apple Development' | head -1 | grep -oE '[A-F0-9]{40}' || true)"
  if [ -n "$identity" ]; then
    echo "signing identity: ${identity:0:8}..."
  else
    identity="-"
    warn "no Apple Development certificate found, signing ad-hoc"
  fi

  xattr -cr "$app"
  local item
  for item in "$sparkle/Versions/B/XPCServices/"*.xpc "$sparkle/Versions/B/Updater.app" "$sparkle/Versions/B/Autoupdate"; do
    if [ -e "$item" ]; then
      codesign --force --sign "$identity" --timestamp=none "$item"
    fi
  done
  codesign --force --sign "$identity" --timestamp=none "$sparkle"
  codesign --force --sign "$identity" --timestamp=none --entitlements "$ROOT/Extension/VibeduckExtension.entitlements" "$appex"
  codesign --force --sign "$identity" --timestamp=none --entitlements "$ROOT/Vibeduck.entitlements" "$app"
  codesign --verify --deep --strict "$app"
  echo "verify: ok"

  local archs version entitlements
  archs="$(lipo -archs "$app/Contents/MacOS/Vibeduck")"
  [[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]] || die "app is not universal (archs: $archs)"
  version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
  [ "$version" = "$VERSION" ] || die "bundle version is $version, expected $VERSION"
  [ -x "$app/Contents/Resources/bin/node" ] || die "bundled node runtime is missing"
  entitlements="$(codesign -d --entitlements :- "$appex" 2>/dev/null || true)"
  [[ "$entitlements" == *app-sandbox* ]] || die "Safari extension lost its sandbox entitlement"
  echo "archs: $archs"
  echo "version: $version"
  echo "node: $(stat -f%z "$app/Contents/Resources/bin/node") bytes"
}

build_app() {
  step "2. Build and sign Vibeduck $VERSION"
  rm -rf "$REL" "$DD"
  mkdir -p "$REL/stage"

  xcodegen generate >/dev/null
  # Fresh derived data: the repo's cache points at a stale path and fails.
  xcodebuild -project Vibeduck.xcodeproj -scheme Vibeduck -configuration Release \
    -derivedDataPath "$DD" -destination 'generic/platform=macOS' \
    CODE_SIGNING_ALLOWED=NO build >"$REL/xcodebuild.log" 2>&1 \
    || { grep -E 'error:' "$REL/xcodebuild.log" | tail -20 >&2; die "xcodebuild failed (full log: $REL/xcodebuild.log)"; }
  local built="$DD/Build/Products/Release/Vibeduck.app"
  [ -d "$built" ] || die "release app not found after build"
  echo "xcodebuild: BUILD SUCCEEDED"

  ditto "$built" "$APP"
  sign_app "$APP"

  step "3. Build DMG"
  "$ROOT/dmg/make-dmg.sh" "$APP" >"$REL/make-dmg.log" 2>&1 \
    || { tail -20 "$REL/make-dmg.log" >&2; die "make-dmg.sh failed (full log: $REL/make-dmg.log)"; }
  cp "$ROOT/Vibeduck.dmg" "$DMG"
  echo "dmg: $DMG ($(stat -f%z "$DMG") bytes)"
}

build_pkg() {
  step "4. Build Sparkle update package"
  local root="$REL/pkg-root" scripts="$REL/pkg-scripts" components="$REL/components.plist"
  rm -rf "$root" "$scripts" "$components"
  mkdir -p "$root"
  ditto "$APP" "$root/Vibeduck.app"
  cp -R "$ROOT/scripts/pkg" "$scripts"
  chmod 755 "$scripts/postinstall"

  pkgbuild --analyze --root "$root" "$components" >/dev/null
  # Install exactly at /Applications/Vibeduck.app, never relocate onto another copy.
  /usr/libexec/PlistBuddy -c "Add :0:BundleIsRelocatable bool false" "$components"
  pkgbuild --root "$root" --component-plist "$components" \
    --identifier com.smithwinter.vibeduck.pkg --version "$VERSION" \
    --install-location /Applications --scripts "$scripts" "$PKG" >/dev/null
  rm -rf "$root" "$components"

  pkgutil --payload-files "$PKG" >"$REL/payload.txt"
  [[ "$(cat "$REL/payload.txt")" == *"Vibeduck.app/Contents/MacOS/Vibeduck"* ]] \
    || die "package payload does not contain the app binary"

  local sign_tool
  sign_tool="$(find "$DD/SourcePackages/artifacts" -name sign_update -type f -path '*Sparkle*' 2>/dev/null | head -1 || true)"
  [ -n "$sign_tool" ] && [ -x "$sign_tool" ] || die "Sparkle sign_update not found under $DD/SourcePackages"
  # The key goes in on stdin and is never printed. The signature is public.
  SIG="$("$sign_tool" -f - -p "$PKG" < "$KEY_FILE")" || die "sign_update failed"
  LEN="$(stat -f%z "$PKG")"
  echo "pkg: $PKG"
  echo "length: $LEN"
  echo "signature: $SIG"
}

write_appcast() {
  step "5. Generate appcast item and update appcast.xml"
  local pubdate desc
  pubdate="$(date -R)"
  desc="$(changelog_html)"
  [ -n "$desc" ] || die "no release notes for $VERSION"

  cat >"$ITEM" <<EOF
        <item>
            <title>Version $VERSION</title>
            <pubDate>$pubdate</pubDate>
            <sparkle:version>$VERSION</sparkle:version>
            <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
            <description><![CDATA[
$desc
            ]]></description>
            <enclosure
                url="$PKG_URL"
                sparkle:installationType="package"
                sparkle:edSignature="$SIG"
                length="$LEN"
                type="application/octet-stream" />
        </item>
EOF

  # Replace any existing item for this version; otherwise insert the new item first.
  local updated="$TMP/appcast.xml"
  awk -v ver="$VERSION" -v item="$ITEM" '
    function place(   line) {
      if (placed) return
      while ((getline line < item) > 0) print line
      close(item)
      placed = 1
    }
    /^[[:space:]]*<item>/ { place(); inblock = 1; buf = "" }
    inblock {
      buf = buf $0 "\n"
      if (index($0, "</item>")) {
        inblock = 0
        if (index(buf, "<sparkle:shortVersionString>" ver "</sparkle:shortVersionString>") == 0) printf "%s", buf
      }
      next
    }
    /<\/channel>/ { place() }
    { print }
  ' "$APPCAST" >"$updated"

  xmllint --noout "$updated" || die "generated appcast.xml is not well-formed"
  grep -qF "$PKG_URL" "$updated" || die "appcast does not contain the package URL"

  cp "$APPCAST" "$APPCAST_BACKUP"
  APPCAST_PENDING=1
  cp "$updated" "$APPCAST"
  echo "appcast item written: $ITEM"
}

tag_release() {
  if git rev-parse -q --verify "refs/tags/v$VERSION" >/dev/null; then
    [ "$(git rev-list -n 1 "v$VERSION")" = "$(git rev-parse HEAD)" ] \
      || die "tag v$VERSION exists at another commit; refusing to move it"
    echo "tag v$VERSION already at HEAD"
  else
    git tag -a "v$VERSION" -m "Vibeduck $VERSION"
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

verify_pkg_download() {
  local got="$TMP/downloaded.pkg" code
  code="$(curl -sL --max-time 900 -o "$got" -w '%{http_code}' "$PKG_URL?t=$(date +%s)")" || return 1
  [ "$code" = 200 ] && cmp -s "$got" "$PKG"
}

verify_appcast() {
  local live="$TMP/live-appcast.xml"
  curl -sL --max-time 60 -o "$live" "$GIST_RAW/appcast.xml?t=$(date +%s)" || return 1
  grep -qF "<title>Version $VERSION</title>" "$live" && grep -qF "$SIG" "$live"
}

dry_run_summary() {
  step "Dry run: nothing published"
  echo "would tag:       v$VERSION (not created in a dry run)"
  echo "would push:      main and tag v$VERSION"
  echo "would upload:    $PKG_URL"
  echo "would release:   v$VERSION on $REPO with $DMG and $PKG"
  echo "artifacts:       $DMG"
  echo "                 $PKG"
  echo "appcast item:    $ITEM"
  echo "appcast.xml is restored to its original content on exit."
}

publish() {
  step "6. Commit appcast, tag, push"
  [ "$(git status --porcelain)" = " M appcast.xml" ] \
    || die "unexpected changes in the working tree after the build; refusing to publish"
  tag_release
  git commit -q -m "chore(release): publish $VERSION appcast" -- appcast.xml
  APPCAST_PENDING=0
  git push origin main
  git push origin "refs/tags/v$VERSION"

  step "7. Publish package and appcast to the Gist"
  local gist="$RELEASE_ROOT/gist"
  rm -rf "$gist"
  git clone -q "$GIST_GIT" "$gist"
  cp "$PKG" "$gist/Vibeduck-$VERSION.pkg"
  cp "$APPCAST" "$gist/appcast.xml"
  git -C "$gist" add -A
  if git -C "$gist" diff --cached --quiet; then
    echo "Gist already has this content"
  else
    git -C "$gist" commit -q -m "Vibeduck $VERSION"
    git -C "$gist" push -q
    echo "Gist updated"
  fi

  step "8. Verify the public download (no credentials)"
  verify_retry verify_pkg_download \
    || die "RELEASE VERIFICATION FAILED: $PKG_URL does not serve $PKG. main and tag v$VERSION are already pushed."
  echo "package: 200 and identical to $PKG"
  verify_retry verify_appcast \
    || die "RELEASE VERIFICATION FAILED: the live appcast does not list version $VERSION with this signature. main and tag v$VERSION are already pushed."
  echo "appcast: lists version $VERSION with this signature"

  if [ "$SKIP_GITHUB" = 1 ]; then
    echo "GitHub release skipped (--skip-github)"
    return
  fi
  step "9. Create GitHub release v$VERSION"
  local notes="$TMP/release-notes.md"
  changelog_section >"$notes"
  gh release create "v$VERSION" -R "$REPO" "$DMG" "$PKG" \
    --title "Vibeduck $VERSION" --notes-file "$notes" --latest
}

preflight
build_app
build_pkg
write_appcast

if [ "$DRY_RUN" = 1 ]; then
  dry_run_summary
  exit 0
fi

publish
step "Released Vibeduck $VERSION"
