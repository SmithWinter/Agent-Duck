#!/bin/bash
# Proves that a dry run cannot publish. A resumed dry run is run end to end against a
# throwaway repo and a PATH of stubs, and the functions that change something outside
# the working tree are called directly; the stubs must record no call that could change
# a remote, a tag or a release.
#
# Usage: scripts/test-release-dry-run.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK" "${TMP:-}"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# The calls that would change something outside the working tree, plus the downloads and
# disk images a dry run has no reason to touch. A dry run may read from git and GitHub,
# so only the writing subcommands are listed.
SIDE_EFFECTS='^git (push|tag|commit|clone|fetch)|^gh release|^gh api -X|^curl |^hdiutil '

no_side_effects() {
  local log="$1" what="$2" hits
  hits="$(grep -E "$SIDE_EFFECTS" "$log" || true)"
  [ -z "$hits" ] || fail "$what made side-effecting calls: $(printf '%s' "$hits" | tr '\n' ' ')"
}

# --- The publishing functions on their own -------------------------------------
# release.sh without its driver, so its functions can be called on their own. The
# driver is the bare `preflight` line at the end of the file.
sed '/^preflight$/,$d' "$ROOT/scripts/release.sh" >"$WORK/release-lib.sh"
grep -q '^publish_resume()' "$WORK/release-lib.sh" \
  || fail "release.sh no longer defines publish_resume()"

CALLS="$WORK/function-calls.log"
: >"$CALLS"
git() { printf 'git %s\n' "$*" >>"$CALLS"; return 0; }
gh() { printf 'gh %s\n' "$*" >>"$CALLS"; return 0; }
curl() { printf 'curl %s\n' "$*" >>"$CALLS"; return 0; }
hdiutil() { printf 'hdiutil %s\n' "$*" >>"$CALLS"; return 0; }

# A version, --dry-run and --resume satisfy the argument parsing the sourced file runs
# on the way to its function definitions.
# shellcheck disable=SC1090
source "$WORK/release-lib.sh" 9.9.9 --dry-run --resume
# The sourced file installs its own EXIT trap; this one keeps the fixtures around only
# as long as the test needs them.
trap 'rm -rf "$WORK" "${TMP:-}"' EXIT

# The committed item a resume reads its signature from.
cat >"$WORK/appcast.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
    <channel>
        <title>Fixture Changelog</title>
        <item>
            <title>Version 9.9.9</title>
            <sparkle:version>9.9.9</sparkle:version>
            <sparkle:shortVersionString>9.9.9</sparkle:shortVersionString>
            <enclosure url="https://example.com/Agent-Duck-9.9.9.dmg" sparkle:edSignature="c2lnbmF0dXJl" length="1" type="application/octet-stream" />
        </item>
    </channel>
</rss>
EOF
APPCAST="$WORK/appcast.xml"

for fn in tag_release push_source publish_dmg publish_source publish_feeds source_release publish_resume; do
  "$fn" >"$WORK/$fn.out" 2>&1 || fail "$fn failed in a dry run: $(cat "$WORK/$fn.out")"
done
no_side_effects "$CALLS" "a dry run of the publishing functions"
grep -q 'would push main and tag v9.9.9 to origin' "$WORK/publish_resume.out" \
  || fail "a resumed dry run did not say it would push: $(cat "$WORK/publish_resume.out")"

# --- The legacy Gist is an official release's business only ---------------------
# A beta never writes the Gist, so its preflight must not read it or demand the scope.
(
  : >"$CALLS"
  gh() {
    printf 'gh %s\n' "$*" >>"$CALLS"
    case "$*" in
      *permissions.push*) printf 'true\n' ;;
    esac
    return 0
  }
  # shellcheck disable=SC1090
  source "$WORK/release-lib.sh" 9.9.9-beta --beta --dry-run
  check_github_access
) >"$WORK/beta.out" 2>&1 || fail "check_github_access failed for a beta: $(cat "$WORK/beta.out")"
if grep -q 'gists/' "$CALLS"; then
  fail "a beta preflight read the legacy Gist: $(cat "$CALLS")"
fi
grep -q 'a beta leaves the legacy Gist alone' "$WORK/beta.out" \
  || fail "a beta preflight did not say it skips the legacy Gist: $(cat "$WORK/beta.out")"

# An official release still checks it, so the beta case above is not passing by
# accident.
(
  : >"$CALLS"
  gh() {
    printf 'gh %s\n' "$*" >>"$CALLS"
    case "$*" in
      *permissions.push*) printf 'true\n' ;;
      *auth*) printf "Token scopes: 'repo', 'gist'\n" ;;
    esac
    return 0
  }
  # shellcheck disable=SC1090
  source "$WORK/release-lib.sh" 9.9.9 --dry-run
  check_github_access
) >"$WORK/official.out" 2>&1 || fail "check_github_access failed for an official release: $(cat "$WORK/official.out")"
grep -q 'gists/' "$CALLS" || fail "an official preflight no longer checks the legacy Gist"

# --- A resumed dry run, end to end ---------------------------------------------
# A throwaway repo that satisfies the preflight, and a PATH of stubs that record every
# call instead of making it.
REPO="$WORK/repo"
mkdir -p "$REPO/scripts" "$WORK/bin"
cp "$ROOT/scripts/release.sh" "$REPO/scripts/release.sh"
printf 'name: Fixture\nsettings:\n  MARKETING_VERSION: "9.9.9"\n  SUPublicEDKey: "fixture-public-key"\n' >"$REPO/project.yml"
for notes in CHANGELOG.md CHANGELOG.vi.md CHANGELOG.agent.md CHANGELOG.agent.vi.md; do
  printf '## 9.9.9\n\n- A fixture note.\n' >"$REPO/$notes"
done
# The preflight only stats the key file; nothing here reads or prints it.
printf 'fixture\n' >"$REPO/sparkle-private-key.txt"
chmod 600 "$REPO/sparkle-private-key.txt"

for feed in appcast.xml appcast-beta.xml; do
  cat >"$REPO/$feed" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
    <channel>
        <title>Fixture Changelog</title>
        <item>
            <title>Version 9.9.9</title>
            <sparkle:version>9.9.9</sparkle:version>
            <sparkle:shortVersionString>9.9.9</sparkle:shortVersionString>
            <enclosure url="https://example.com/Agent-Duck-9.9.9.dmg" sparkle:edSignature="c2lnbmF0dXJl" length="1" type="application/octet-stream" />
        </item>
    </channel>
</rss>
EOF
  cp "$REPO/$feed" "$WORK/$feed.pristine"
done

E2E_CALLS="$WORK/e2e-calls.log"
: >"$E2E_CALLS"
export STUB_LOG="$E2E_CALLS"

# Every tool the preflight looks for, answering nothing and succeeding.
for tool in xcodegen xcodebuild xmllint codesign ditto lipo otool swift curl python3 hdiutil security; do
  cat >"$WORK/bin/$tool" <<'EOF'
#!/bin/bash
printf '%s %s\n' "$(basename "$0")" "$*" >>"$STUB_LOG"
exit 0
EOF
  chmod +x "$WORK/bin/$tool"
done

# git answers the read-only questions a resumed dry run asks: HEAD is the appcast
# commit, the branch is main, the tree is clean and the tag does not exist yet.
cat >"$WORK/bin/git" <<'EOF'
#!/bin/bash
printf 'git %s\n' "$*" >>"$STUB_LOG"
case "$1" in
  log) printf 'chore(release): publish 9.9.9 appcast\n' ;;
  rev-parse)
    case "$*" in
      *--verify*) exit 1 ;;
      *--abbrev-ref*) printf 'main\n' ;;
      *) printf '0123456789abcdef0123456789abcdef01234567\n' ;;
    esac
    ;;
esac
exit 0
EOF
chmod +x "$WORK/bin/git"

# gh answers the access checks the preflight makes.
cat >"$WORK/bin/gh" <<'EOF'
#!/bin/bash
printf 'gh %s\n' "$*" >>"$STUB_LOG"
case "$*" in
  *permissions.push*) printf 'true\n' ;;
  *auth*) printf "Token scopes: 'repo', 'gist'\n" ;;
esac
exit 0
EOF
chmod +x "$WORK/bin/gh"

# swift derives the public key from the private one. The preflight compares it with
# SUPublicEDKey, so the stub answers with the value the fixture project.yml declares.
cat >"$WORK/bin/swift" <<'EOF'
#!/bin/bash
printf 'swift %s\n' "$*" >>"$STUB_LOG"
printf 'fixture-public-key\n'
exit 0
EOF
chmod +x "$WORK/bin/swift"

set +e
PATH="$WORK/bin:$PATH" SKIP_TESTS=1 bash "$REPO/scripts/release.sh" 9.9.9 --resume --dry-run \
  >"$WORK/e2e.out" 2>&1
status=$?
set -e
[ "$status" = 0 ] || fail "a resumed dry run exited $status: $(cat "$WORK/e2e.out")"

no_side_effects "$E2E_CALLS" "a resumed dry run"
grep -q 'would push main and tag v9.9.9 to origin' "$WORK/e2e.out" \
  || fail "the resumed dry run did not say it would push: $(cat "$WORK/e2e.out")"
grep -q 'Dry run: nothing published' "$WORK/e2e.out" \
  || fail "the resumed dry run did not end with the dry-run summary: $(cat "$WORK/e2e.out")"
for feed in appcast.xml appcast-beta.xml; do
  cmp -s "$REPO/$feed" "$WORK/$feed.pristine" \
    || fail "the resumed dry run rewrote $feed"
done

printf 'ok: a dry run publishes nothing\n'
