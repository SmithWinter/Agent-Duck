#!/bin/bash
# Runs everything that has to be green before a release: the XCTest suite, the
# appcast writer's own tests, the proof that a dry run cannot publish, and the
# check that the copy tables match their source.
#
# Usage: scripts/test.sh
#   DD=/some/path   reuse a DerivedData folder (default: .build/test-dd)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
DD="${DD:-$ROOT/.build/test-dd}"

step() { printf '\n== %s\n' "$1"; }

# ProcessSupervisorTests wait on real processes with deadlines tuned for a dev
# machine. A two-core CI runner running test classes side by side misses them,
# so CI runs the suite serially.
PARALLEL_FLAG=""
if [ "${CI:-}" = "true" ]; then
  PARALLEL_FLAG="-parallel-testing-enabled NO"
fi

# VERBOSE=1 adds -verbose so script-phase output (e.g. Build Engine's SwiftPM
# run) lands in the log instead of only in the xcresult.
VERBOSE_FLAG=""
if [ "${VERBOSE:-0}" = "1" ]; then
  VERBOSE_FLAG="-verbose"
fi

step "xcodegen project"
# The release regenerates the project before building, so the gate must test the
# regenerated project too: a stale tracked .xcodeproj would pass here while the
# shipped test bundle silently misses files (or fails on ones it suddenly gains).
# Resources/engine is gitignored and built by the "Build Engine" script phase, but
# XcodeGen needs the folder to exist, so recreate it after a cache cleanup.
mkdir -p Resources/engine
xcodegen generate
if ! git diff --quiet --exit-code -- Vibeduck.xcodeproj; then
  git checkout -- Vibeduck.xcodeproj
  echo "fail: Vibeduck.xcodeproj is stale — run xcodegen generate and commit the result" >&2
  exit 1
fi

step "xcodebuild test"
# While the installed app is running, the test host must build under the testhost
# bundle id or xcodebuild cannot launch the tests. The setting has to be passed as
# an argument (an env var does not reach it); CI has no installed app, so adds none.
TESTHOST_ARG=""
installed_app="$(find /Applications "$HOME/Applications" -maxdepth 1 -name 'Agent Duck.app' -type d 2>/dev/null | head -1 || true)"
if [ -n "$installed_app" ]; then
  TESTHOST_ARG="PRODUCT_BUNDLE_IDENTIFIER=com.smithwinter.agentduck.testhost"
  # The test host reads its language from its own defaults domain, so pin it to
  # English: a debug run of the app under the testhost id (or the installed app
  # writing vi) would otherwise make the English-string assertions fail.
  defaults write com.smithwinter.agentduck.testhost AppleLanguages -array en
fi
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath "$DD" $PARALLEL_FLAG $TESTHOST_ARG $VERBOSE_FLAG

step "appcast writer"
bash scripts/test-appcast-insert.sh

step "release dry run"
bash scripts/test-release-dry-run.sh

step "re-sign refusal sweep"
bash scripts/test-resign-refusal.sh

step "copy tables"
python3 -I scripts/gen-copy.py --check

step "localization literals"
# Every literal key in Sources/ must resolve: String(localized:) against the vi
# table, copy()/T()/CopyText() against the copy JSON. The copy tables only cover
# the second pipeline; neither is visible to gen-copy.py --check.
bash scripts/test-localization-literals.sh

step "docs anchors"
# docs/ cites source as `File.swift:NN`. Two mistakes in those anchors read as
# fine and fail as nothing: a lost colon (`File.swift295`) and a line past the
# end of the file after a source edit shifted it. Both shipped before this step
# existed; the docs keep their own verification blocks for line-level drift,
# which no script can judge.
python3 -I scripts/check-docs-anchors

step "batch test picker"
# Hermetic smoke test of scripts/batch-test.sh: a fake Chrome profile in a temp
# dir, dry run only, so no engine build and no real conversion happen here.
bt_fix="$(mktemp -d)"
bt_empty="$(mktemp -d)"
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  d="$bt_fix/Default/Extensions/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa$i/1.$i.0"
  mkdir -p "$d"
  printf '{ "manifest_version": 3, "name": "Ext %s", "version": "1.%s.0" }\n' "$i" "$i" >"$d/manifest.json"
done
bt_out1="$(bash scripts/batch-test.sh --local --dry-run --chrome-dir "$bt_fix" -n 10 -s 42 | grep '^  a')"
bt_out2="$(bash scripts/batch-test.sh --local --dry-run --chrome-dir "$bt_fix" -n 10 -s 42 | grep '^  a')"
[ "$(printf '%s\n' "$bt_out1" | grep -c .)" = 10 ] || { echo "picker did not select 10 of 12" >&2; rm -rf "$bt_fix" "$bt_empty"; exit 1; }
[ "$bt_out1" = "$bt_out2" ] || { echo "same seed picked a different set" >&2; rm -rf "$bt_fix" "$bt_empty"; exit 1; }
if bash scripts/batch-test.sh --local --dry-run --chrome-dir "$bt_empty" -n 5 >/dev/null 2>&1; then
  echo "an empty Chrome root must exit 2" >&2; rm -rf "$bt_fix" "$bt_empty"; exit 1
fi
# The one stats file: a fake run dir with one passing log must yield a STATS.md.
bt_run="$bt_fix/run1"
mkdir -p "$bt_run"
printf '{"v":1,"seq":1,"type":"phase","phase":"extracting","detail":"1.0.0"}\n{"v":1,"seq":2,"type":"result","phase":"building","ok":true,"durationMs":123,"counts":{"transforms":1,"issues":0,"blockingIssues":0},"reportPath":"-"}\n' \
  >"$bt_run/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-Demo.jsonl"
printf '0\n' >"$bt_run/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-Demo.jsonl.exit"
bash scripts/batch-test.sh --stats-dir "$bt_run" >/dev/null
grep -q "| PASS |" "$bt_run/STATS.md" || { echo "stats file has no PASS row" >&2; rm -rf "$bt_fix" "$bt_empty"; exit 1; }
grep -q "https://chromewebstore.google.com/detail/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" "$bt_run/STATS.md" \
  || { echo "stats file has no Web Store link" >&2; rm -rf "$bt_fix" "$bt_empty"; exit 1; }
# The detailed report: the same fake run must yield a REPORTS.md with the
# extension heading, the Web Store link, and the raw-log block.
bash scripts/batch-test.sh --reports-dir "$bt_run" >/dev/null
grep -q "### Demo" "$bt_run/REPORTS.md" || { echo "report has no extension heading" >&2; rm -rf "$bt_fix" "$bt_empty"; exit 1; }
grep -q "https://chromewebstore.google.com/detail/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" "$bt_run/REPORTS.md" \
  || { echo "report has no Web Store link" >&2; rm -rf "$bt_fix" "$bt_empty"; exit 1; }
grep -q "Quá trình — log thô (2 dòng)" "$bt_run/REPORTS.md" \
  || { echo "report has no raw-log block" >&2; rm -rf "$bt_fix" "$bt_empty"; exit 1; }
# ids_from_html (the --from-store picker's parser) must pull the 32-char a-p ids
# out of /detail/<slug>/<id> links, dedupe them, and reject lookalikes.
eval "$(sed -n '/^ids_from_html()/,/^}/p' scripts/batch-test.sh)"
bt_ids="$(printf '%s\n' \
  '<a href="/detail/Dark%20Reader/eimadpbcbfnmbkopoojfekhnkhdbieeh">' \
  '<a href="/detail/uBlock%20Origin/cjpalhdlnbpafiamejdnhcphjbkeiagm">' \
  '<a href="/detail/Dark%20Reader/eimadpbcbfnmbkopoojfekhnkhdbieeh">' \
  '<a href="/detail/not-an-extension/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz">' \
  | ids_from_html)"
[ "$bt_ids" = "$(printf 'cjpalhdlnbpafiamejdnhcphjbkeiagm\neimadpbcbfnmbkopoojfekhnkhdbieeh')" ] \
  || { echo "ids_from_html misparsed the fixture" >&2; rm -rf "$bt_fix" "$bt_empty"; exit 1; }
rm -rf "$bt_fix" "$bt_empty"
echo "ok: batch test picker + stats + reports + store id parser"

printf '\nall green\n'
