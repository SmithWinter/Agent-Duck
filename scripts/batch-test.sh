#!/bin/bash
# Batch conversion test: pick N random extensions installed in Chrome, convert
# each one to Safari with the native engine, and follow every run's JSONL log.
#
# Usage: scripts/batch-test.sh [-n COUNT] [-j JOBS] [-s SEED] [--install] [--dry-run] [--chrome-dir DIR]
#   -n COUNT        how many random extensions to pick (default 10)
#   -j JOBS         conversions in parallel (default 1; each run spawns xcodebuild,
#                   and with JOBS>1 the logs are not streamed, only saved)
#   -s SEED         seed for the random pick, to reproduce a selection
#   --install       pass --install to the engine (lands each .app in /Applications;
#                   off by default so a test never touches the real install location)
#   --dry-run       only list the picked extensions, convert nothing, build nothing
#   --chrome-dir    Chrome root to read profiles from
#                   (default: ~/Library/Application Support/Google/Chrome)
#
# Env: BIN=/path/to/vibeduck-engine uses that binary instead of building Engine/.
#
# Every run's full JSONL log lands in .build/batch-test/<timestamp>/ next to a
# summary.tsv; the script exits 0 only when every picked extension converted ok.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

COUNT=10
JOBS=1
SEED=""
INSTALL=0
DRY_RUN=0
CHROME_ROOT="$HOME/Library/Application Support/Google/Chrome"

usage() { sed -n '2,17p' "$0"; }
while [ $# -gt 0 ]; do
  case "$1" in
    -n) COUNT="$2"; shift 2 ;;
    -j) JOBS="$2"; shift 2 ;;
    -s) SEED="$2"; shift 2 ;;
    --install) INSTALL=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    --chrome-dir) CHROME_ROOT="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done
[[ "$COUNT" =~ ^[1-9][0-9]*$ ]] || { echo "-n needs a positive integer" >&2; exit 2; }
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "-j needs a positive integer" >&2; exit 2; }

# Every profile's installed extensions live unpacked at
# <profile>/Extensions/<id>/<version>/manifest.json; each picked folder is zipped
# on the fly before the engine run, since the engine takes archives only.
# bash 3.2 (macOS) has no mapfile; read into the array line by line.
CANDIDATES=()
while IFS= read -r line; do CANDIDATES+=("$line"); done < <(find "$CHROME_ROOT" -type f -path '*/Extensions/*/*/manifest.json' -print 2>/dev/null \
  | sed 's|/manifest.json$||' | sort -u)
if [ "${#CANDIDATES[@]}" -eq 0 ]; then
  echo "no installed Chrome extensions found under $CHROME_ROOT" >&2
  exit 2
fi

# Pick COUNT at random (python3, not shuf, so -s can make the pick reproducible).
PICKED=()
while IFS= read -r line; do PICKED+=("$line"); done < <(python3 -I - "$COUNT" "$SEED" "${CANDIDATES[@]}" <<'PY'
import random, sys
count, seed, candidates = int(sys.argv[1]), sys.argv[2], sys.argv[3:]
if seed:
    random.seed(int(seed))
for path in random.sample(candidates, min(count, len(candidates))):
    print(path)
PY
)

manifest_field() { # manifest_field <dir> <key>
  python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2], "?"))' \
    "$1/manifest.json" "$2" 2>/dev/null || echo '?'
}

sanitize() { printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '_'; }

RUN_DIR="$ROOT/.build/batch-test/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$RUN_DIR"
EXTRA_ARGS=()
[ "$INSTALL" = 1 ] && EXTRA_ARGS+=(--install)
export EXTRA_ARGS

# Reads one run's JSONL log and prints a one-line verdict; used live after each
# run and again for the final summary.
summarize_one() { # summarize_one <log>
  python3 -I - "$1" <<'PY'
import json, sys
path = sys.argv[1]
result, error, seqs = None, None, []
with open(path, errors="replace") as fh:
    for line in fh:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if "seq" in event:
            seqs.append(event["seq"])
        if event.get("type") == "result":
            result = event
        elif event.get("type") == "error":
            error = event
gaps = sum(1 for a, b in zip(seqs, seqs[1:]) if b != a + 1) + (1 if seqs and seqs[0] != 1 else 0)
if result is not None:
    counts = result.get("counts", {})
    print(f"{'PASS' if result.get('ok') else 'FAIL'} "
          f"{result.get('durationMs', 0)}ms "
          f"transforms={counts.get('transforms', 0)} issues={counts.get('issues', 0)} "
          f"blocking={counts.get('blockingIssues', 0)} seqGaps={gaps} "
          f"report={result.get('reportPath', '-')}")
elif error is not None:
    print(f"ERROR {error.get('code', '?')} seqGaps={gaps}")
else:
    print(f"ERROR no-result seqGaps={gaps}")
PY
}

run_one() { # run_one <version-dir>
  local src="$1"
  local id name log
  id="$(basename "$(dirname "$src")")"
  name="$(sanitize "$(manifest_field "$src" name)")"
  log="$RUN_DIR/${id}-${name}.jsonl"
  # The engine takes archives, not folders: zip the unpacked Chrome extension
  # on the fly (manifest.json lands at the zip root, which the engine reads).
  local tmp zip
  tmp="$(mktemp -d)"
  zip="$tmp/input.zip"
  ( cd "$src" && zip -qr "$zip" . )
  local code=0
  if [ "$JOBS" = 1 ]; then
    # Stream the log so the run can be followed live, keeping the engine's exit code.
    "$BIN" "$zip" --contract-version 1 "${EXTRA_ARGS[@]}" > >(tee "$log") 2>&1 || code=$?
  else
    "$BIN" "$zip" --contract-version 1 "${EXTRA_ARGS[@]}" >"$log" 2>&1 || code=$?
  fi
  rm -rf "$tmp"
  printf '%s\n' "$code" >"$log.exit"
  printf '%-34s ' "$id $(manifest_field "$src" version)"
  summarize_one "$log"
}
export -f run_one summarize_one manifest_field sanitize
export RUN_DIR JOBS

if [ "$DRY_RUN" = 1 ]; then
  echo "would convert ${#PICKED[@]} of ${#CANDIDATES[@]} installed extensions (run dir $RUN_DIR):"
  for src in "${PICKED[@]}"; do
    id="$(basename "$(dirname "$src")")"
    printf '  %s  %s %s\n    %s\n' "$id" "$(manifest_field "$src" name)" "$(manifest_field "$src" version)" "$src"
  done
  exit 0
fi

if [ -z "${BIN:-}" ]; then
  swift build --package-path Engine >/dev/null
  BIN="$(swift build --package-path Engine --show-bin-path)/vibeduck-engine"
fi
export BIN
[ -x "$BIN" ] || { echo "engine binary not found or not executable: $BIN" >&2; exit 2; }

echo "== batch test: ${#PICKED[@]} of ${#CANDIDATES[@]} extensions, jobs=$JOBS, engine=$BIN"
echo "== logs: $RUN_DIR"
printf '%s\n' "${PICKED[@]}" | xargs -P "$JOBS" -I{} bash -c 'run_one "$1"' _ {}

# Final summary table over every log, then the verdict.
python3 -I - "$RUN_DIR" <<'PY'
import json, os, sys
run_dir = sys.argv[1]
rows = []
for name in sorted(os.listdir(run_dir)):
    if not name.endswith(".jsonl"):
        continue
    log = os.path.join(run_dir, name)
    code_path = log + ".exit"
    code = open(code_path).read().strip() if os.path.exists(code_path) else "?"
    result, error = None, None
    with open(log, errors="replace") as fh:
        for line in fh:
            line = line.strip()
            if not line.startswith("{"):
                continue
            try:
                event = json.loads(line)
            except ValueError:
                continue
            if event.get("type") == "result":
                result = event
            elif event.get("type") == "error":
                error = event
    if result is not None:
        counts = result.get("counts", {})
        verdict = "PASS" if result.get("ok") and code == "0" else "FAIL"
        rows.append((verdict, name, code, f"{result.get('durationMs', 0)}ms",
                     f"t={counts.get('transforms', 0)} i={counts.get('issues', 0)} b={counts.get('blockingIssues', 0)}",
                     result.get("reportPath", "-")))
    else:
        rows.append(("ERROR", name, code, "-", (error or {}).get("code", "no-result"), "-"))
with open(os.path.join(run_dir, "summary.tsv"), "w") as fh:
    fh.write("verdict\tlog\texit\tduration\tdetail\treport\n")
    for row in rows:
        fh.write("\t".join(row) + "\n")
print("\n== summary (also in summary.tsv)")
for row in rows:
    print("  %-5s %-40s exit=%s %-8s %s" % (row[0], row[1], row[2], row[3], row[4]))
bad = [r for r in rows if r[0] != "PASS"]
print(f"== {len(rows) - len(bad)}/{len(rows)} passed; logs in {run_dir}")
sys.exit(1 if bad else 0)
PY
