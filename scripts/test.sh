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

step "xcodebuild test"
xcodebuild test -project Vibeduck.xcodeproj -scheme Vibeduck \
  -destination 'platform=macOS' -derivedDataPath "$DD" $PARALLEL_FLAG

step "appcast writer"
bash scripts/test-appcast-insert.sh

step "release dry run"
bash scripts/test-release-dry-run.sh

step "copy tables"
python3 -I scripts/gen-copy.py --check

printf '\nall green\n'
