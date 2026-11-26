#!/bin/bash
# Batch conversion test: pick N random extensions installed in Chrome, convert
# each one to Safari with the native engine, and follow every run's JSONL log.
#
# Usage: scripts/batch-test.sh [-n COUNT] [-j JOBS] [-s SEED] [--install] [--dry-run] [--chrome-dir DIR]
#                            [--stats-only] [--stats-dir DIR]
#   -n COUNT        how many random extensions to pick (default 10)
#   -j JOBS         conversions in parallel (default 1; each run spawns xcodebuild,
#                   and with JOBS>1 the logs are not streamed, only saved)
#   -s SEED         seed for the random pick, to reproduce a selection
#   --install       pass --install to the engine (lands each .app in /Applications;
#                   off by default so a test never touches the real install location)
#   --dry-run       only list the picked extensions, convert nothing, build nothing
#   --chrome-dir    Chrome root to read profiles from
#                   (default: ~/Library/Application Support/Google/Chrome)
#   --stats-only    convert nothing; regenerate the stats file
#                   .build/batch-test/STATS.md from every existing run
#   --stats-dir DIR regenerate stats for a single run dir (writes DIR/STATS.md)
#   --reports-only  convert nothing; regenerate the detailed report
#                   .build/batch-test/REPORTS.md from every existing run
#   --reports-dir DIR regenerate the report for a single run dir (DIR/REPORTS.md)
#
# Env: BIN=/path/to/vibeduck-engine uses that binary instead of building Engine/.
#
# Every run's full JSONL log lands in .build/batch-test/<timestamp>/ next to a
# summary.tsv; after every run the two follow-along files are rewritten:
# .build/batch-test/STATS.md (aggregate stats) and .build/batch-test/REPORTS.md
# (per-extension report: name, Web Store link, input, output, full process log).
# The script exits 0 only when every picked extension converted ok.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

COUNT=10
JOBS=1
SEED=""
INSTALL=0
DRY_RUN=0
CHROME_ROOT="$HOME/Library/Application Support/Google/Chrome"

usage() { sed -n '2,/^set -euo pipefail$/p' "$0" | sed '$d'; }
while [ $# -gt 0 ]; do
  case "$1" in
    -n) COUNT="$2"; shift 2 ;;
    -j) JOBS="$2"; shift 2 ;;
    -s) SEED="$2"; shift 2 ;;
    --install) INSTALL=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    --chrome-dir) CHROME_ROOT="$2"; shift 2 ;;
    --stats-only) STATS_ONLY=1; shift ;;
    --stats-dir) STATS_DIR="$2"; shift 2 ;;
    --reports-only) REPORTS_ONLY=1; shift ;;
    --reports-dir) REPORTS_DIR="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done
STATS_ONLY="${STATS_ONLY:-0}"
STATS_DIR="${STATS_DIR:-}"
REPORTS_ONLY="${REPORTS_ONLY:-0}"
REPORTS_DIR="${REPORTS_DIR:-}"
[[ "$COUNT" =~ ^[1-9][0-9]*$ ]] || { echo "-n needs a positive integer" >&2; exit 2; }
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "-j needs a positive integer" >&2; exit 2; }

# write_stats <out.md> <run|all|single> <run_dir> <bt_root> — writes the one stats
# file (markdown) over the given run dirs. mode "run" also rewrites the fresh
# run's summary.tsv and exits 1 when anything did not pass.
write_stats() {
  python3 -I - "$@" <<'PY'
import json, os, sys, datetime

out_path, mode, run_dir, bt_root = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

def parse_log(log):
    result, error, issues, seqs = None, None, [], []
    extracting = None
    with open(log, errors="replace") as fh:
        for line in fh:
            line = line.strip()
            if not line.startswith("{"):
                continue
            try:
                e = json.loads(line)
            except ValueError:
                continue
            if "seq" in e:
                seqs.append(e["seq"])
            t = e.get("type")
            if t == "phase" and e.get("phase") == "extracting" and extracting is None:
                extracting = e.get("detail")
            elif t == "result":
                result = e
            elif t == "error":
                error = e
            elif t == "issue":
                issues.append(e)
    gaps = (1 if seqs and seqs[0] != 1 else 0) + \
           sum(1 for a, b in zip(seqs, seqs[1:]) if b != a + 1)
    return result, error, issues, gaps, extracting

def parse_run(rd):
    rows = []
    for name in sorted(os.listdir(rd)):
        if not name.endswith(".jsonl"):
            continue
        log = os.path.join(rd, name)
        base = name[:-len(".jsonl")]
        rid = base.split("-", 1)[0]
        shown = base.split("-", 1)[1] if "-" in base else base
        meta = {}
        mp = log + ".meta"
        if os.path.exists(mp):
            for line in open(mp, errors="replace"):
                k, _, v = line.rstrip("\n").partition("\t")
                meta[k] = v
        code = "?"
        ep = log + ".exit"
        if os.path.exists(ep):
            code = open(ep).read().strip()
        result, error, issues, gaps, extracting = parse_log(log)
        # Logs from before .meta existed still carry the version in the
        # extracting phase's detail (the input archive's name); accept it only
        # when it looks like a version, not like "input.zip".
        version = meta.get("version")
        if not version and extracting:
            cand = extracting
            for suffix in (".zip", ".crx"):
                if cand.endswith(suffix):
                    cand = cand[:-len(suffix)]
            if cand[:1].isdigit():
                version = cand
        if not version:
            version = "?"
        row = dict(run=os.path.basename(rd.rstrip("/")), log=name, id=rid,
                   name=meta.get("name") or shown, version=version,
                   exit=code, gaps=gaps, issues=issues, src=meta.get("src", ""))
        if result is not None:
            c = result.get("counts", {})
            row.update(verdict="PASS" if result.get("ok") and code == "0" else "FAIL",
                       ms=result.get("durationMs", 0), t=c.get("transforms", 0),
                       i=c.get("issues", 0), b=c.get("blockingIssues", 0),
                       err="-", report=result.get("reportPath", "-"))
        else:
            row.update(verdict="ERROR", ms=None, t=0, i=len(issues), b=0,
                       err=(error or {}).get("code", "no-result"), report="-")
        rows.append(row)
    return rows

if mode == "single":
    run_dirs = [run_dir]
else:
    base = bt_root or os.path.dirname(run_dir.rstrip("/"))
    run_dirs = [os.path.join(base, d) for d in sorted(os.listdir(base))]
    run_dirs = [d for d in run_dirs
                if os.path.isdir(d) and any(n.endswith(".jsonl") for n in os.listdir(d))]

rows, history = [], []
for rd in run_dirs:
    rrows = parse_run(rd)
    rows.extend(rrows)
    if rrows:
        ms = [r["ms"] for r in rrows if r["ms"] is not None]
        history.append((os.path.basename(rd.rstrip("/")), len(rrows),
                        sum(1 for r in rrows if r["verdict"] == "PASS"),
                        round(sum(ms) / len(ms)) if ms else 0,
                        ",".join(sorted({r["err"] for r in rrows if r["err"] != "-"})) or "-"))

n = len(rows)
p = sum(1 for r in rows if r["verdict"] == "PASS")
f = sum(1 for r in rows if r["verdict"] == "FAIL")
e = sum(1 for r in rows if r["verdict"] == "ERROR")
ms_all = [r["ms"] for r in rows if r["ms"] is not None]
avg_ms = round(sum(ms_all) / len(ms_all)) if ms_all else 0
max_ms = max(ms_all) if ms_all else 0
errs = sorted({r["err"] for r in rows if r["err"] != "-"})
cats = {}
for r in rows:
    for iss in r["issues"]:
        cats.setdefault(iss.get("category", "?"), []).append((r, iss))

scope = ("run `%s`" % run_dir) if mode == "single" else ("mọi run trong `%s`" % (bt_root or "?"))
L = ["# Thống kê batch test", "",
     "- Phạm vi: %s" % scope,
     "- Cập nhật: %s" % datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
     "- File này tự viết lại sau mỗi lần chạy `scripts/batch-test.sh`; làm mới tay (không convert lại): `bash scripts/batch-test.sh --stats-only`",
     "", "## Tổng hợp", "",
     "| chỉ số | giá trị |", "|---|---|",
     "| extension đã convert | %d |" % n,
     "| PASS / FAIL / ERROR | %d / %d / %d (%.0f%% pass) |" % (p, f, e, (100.0 * p / n) if n else 0),
     "| thời gian TB / max / tổng | %d ms / %d ms / %.1f s |" % (avg_ms, max_ms, sum(ms_all) / 1000.0),
     "| transforms / issues / blocking / seqGaps | %d / %d / %d / %d |" % (
         sum(r["t"] for r in rows), sum(r["i"] for r in rows),
         sum(r["b"] for r in rows), sum(r["gaps"] for r in rows)),
     "| error codes | %s |" % (", ".join(errs) or "-"), ""]
if mode != "single" and history:
    L += ["## Theo từng lần chạy", "",
          "| run | số ext | pass | TB (ms) | lỗi |", "|---|---|---|---|---|"]
    for h in history:
        L.append("| %s | %d | %d | %d | %s |" % h)
    L.append("")
L += ["## Chi tiết từng extension", "",
      "| verdict | run | id | tên | version | exit | ms | t | i | b | gaps | lỗi | report |",
      "|---|---|---|---|---|---|---|---|---|---|---|---|---|"]
for r in rows:
    L.append("| %s | %s | %s | %s | %s | %s | %s | %d | %d | %d | %d | %s | %s |" % (
        r["verdict"], r["run"], r["id"], r["name"], r["version"], r["exit"],
        r["ms"] if r["ms"] is not None else "-", r["t"], r["i"], r["b"],
        r["gaps"], r["err"], r["report"]))
L.append("")

# The report proper: per test run, which extensions were in it and their Web Store
# links (the Chrome id is the directory name, and the store resolves by id).
by_run = {}
for r in rows:
    by_run.setdefault(r["run"], []).append(r)
L += ["## Extension theo từng lần test (link Chrome Web Store)", ""]
for run_id, rrows in by_run.items():
    L.append("### Lần test %s — %d extension" % (run_id, len(rrows)))
    L.append("")
    L.append("| tên | version | verdict | ms | Chrome Web Store | nguồn |")
    L.append("|---|---|---|---|---|---|")
    for r in rrows:
        link = "https://chromewebstore.google.com/detail/%s" % r["id"]
        L.append("| %s | %s | %s | %s | [%s](%s) | `%s` |" % (
            r["name"], r["version"], r["verdict"],
            r["ms"] if r["ms"] is not None else "-", r["id"], link, r.get("src", "")))
    L.append("")
if cats:
    L += ["## Issues theo category", "", "| category | số lần |", "|---|---|"]
    for c, lst in sorted(cats.items(), key=lambda kv: -len(kv[1])):
        L.append("| %s | %d |" % (c, len(lst)))
    L += ["", "### Issue điển hình (tối đa 20)"]
    shown = 0
    for r in rows:
        for iss in r["issues"]:
            if shown >= 20:
                break
            L.append("- `%s` (%s): [%s] %s" % (r["name"], r["run"],
                                               iss.get("category", "?"), iss.get("message", "")))
            shown += 1
    L.append("")

with open(out_path, "w") as fh:
    fh.write("\n".join(L) + "\n")

if mode == "run" and run_dir:
    with open(os.path.join(run_dir, "summary.tsv"), "w") as fh:
        fh.write("verdict\tlog\texit\tduration\tdetail\treport\n")
        for r in rows:
            if r["run"] != os.path.basename(run_dir.rstrip("/")):
                continue
            fh.write("%s\t%s\t%s\t%s\tt=%d i=%d b=%d\t%s\n" % (
                r["verdict"], r["log"], r["exit"],
                "%dms" % r["ms"] if r["ms"] is not None else "-",
                r["t"], r["i"], r["b"], r["report"]))

print("== stats: %s" % out_path)
print("   %d/%d passed, TB %d ms, errors: %s" % (p, n, avg_ms, ", ".join(errs) or "-"))
sys.exit(1 if mode == "run" and (f or e) else 0)
PY
}

# write_reports <out.md> <run|all|single> <run_dir> <bt_root> — writes the detailed
# per-extension report: name, Web Store link, input, output, and the full process
# log (event table + raw JSONL in a collapsible block).
write_reports() {
  python3 -I - "$@" <<'PY'
import json, os, sys, datetime

out_path, mode, run_dir, bt_root = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
RAW_CAP = 400

def events_of(log):
    events = []
    with open(log, errors="replace") as fh:
        for line in fh:
            line = line.rstrip("\n")
            if not line.strip():
                continue
            if line.startswith("{"):
                try:
                    events.append(json.loads(line))
                    continue
                except ValueError:
                    pass
            events.append({"raw": line})
    return events

def meta_of(log):
    meta = {}
    mp = log + ".meta"
    if os.path.exists(mp):
        for line in open(mp, errors="replace"):
            k, _, v = line.rstrip("\n").partition("\t")
            meta[k] = v
    return meta

if mode == "single":
    run_dirs = [run_dir]
else:
    base = bt_root or os.path.dirname(run_dir.rstrip("/"))
    run_dirs = [os.path.join(base, d) for d in sorted(os.listdir(base))]
    run_dirs = [d for d in run_dirs
                if os.path.isdir(d) and any(n.endswith(".jsonl") for n in os.listdir(d))]

L = ["# Báo cáo chi tiết các lần batch test", "",
     "- Cập nhật: %s" % datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
     "- File này tự viết lại sau mỗi lần chạy `scripts/batch-test.sh`; làm mới tay (không convert lại): `bash scripts/batch-test.sh --reports-only`",
     "- Log gốc của từng extension là file `.jsonl` trong run dir; mục \"Quá trình\" dưới đây chép nguyên log đó.",
     ""]

run_count = 0
for rd in run_dirs:
    run_id = os.path.basename(rd.rstrip("/"))
    entries = []
    for name in sorted(os.listdir(rd)):
        if not name.endswith(".jsonl"):
            continue
        log = os.path.join(rd, name)
        code = "?"
        ep = log + ".exit"
        if os.path.exists(ep):
            code = open(ep).read().strip()
        events = events_of(log)
        result = next((e for e in reversed(events)
                       if isinstance(e, dict) and e.get("type") == "result"), None)
        error = next((e for e in reversed(events)
                      if isinstance(e, dict) and e.get("type") == "error"), None)
        artifacts = [e for e in events if isinstance(e, dict) and e.get("type") == "artifact"]
        base = name[:-len(".jsonl")]
        rid = base.split("-", 1)[0]
        shown = base.split("-", 1)[1] if "-" in base else base
        # Logs from before .meta existed still carry the version in the
        # extracting phase's detail (the input archive's name); accept it only
        # when it looks like a version, not like "input.zip".
        version = meta_of(log).get("version")
        if not version:
            extracting = next((e.get("detail") for e in events
                               if isinstance(e, dict) and e.get("type") == "phase"
                               and e.get("phase") == "extracting" and e.get("detail")), None)
            if extracting:
                cand = extracting
                for suffix in (".zip", ".crx"):
                    if cand.endswith(suffix):
                        cand = cand[:-len(suffix)]
                if cand[:1].isdigit():
                    version = cand
        entries.append(dict(log=log, meta=meta_of(log), code=code, events=events,
                            result=result, error=error, artifacts=artifacts,
                            id=rid, shown=shown, version=version or "?"))
    if not entries:
        continue
    run_count += 1
    L.append("## Lần test %s — %d extension" % (run_id, len(entries)))
    L.append("")
    for en in entries:
        meta = en["meta"]
        result, error = en["result"], en["error"]
        name = meta.get("name") or en["shown"]
        version = en["version"]
        if result is not None:
            verdict = "PASS" if result.get("ok") and en["code"] == "0" else "FAIL"
            ms = result.get("durationMs", 0)
        else:
            verdict, ms = "ERROR", None
        L.append("### %s %s — %s%s" % (name, version, verdict,
                                       (" (%d ms)" % ms) if ms is not None else ""))
        L.append("")
        L.append("- Chrome Web Store: https://chromewebstore.google.com/detail/%s" % en["id"])
        L.append("- Đầu vào: `%s`" % (meta.get("src") or "(run cũ, không ghi meta)"))
        if result is not None:
            L.append("- Đầu ra: app `%s` · bundle `%s` · report `%s`" % (
                result.get("appPath", "-"), result.get("bundleID", "-"),
                result.get("reportPath", "-")))
        elif error is not None:
            L.append("- Đầu ra: LỖI `%s` — %s (%s)" % (
                error.get("code"), error.get("message"), error.get("detail", "")))
        for a in en["artifacts"]:
            L.append("- Artifact (%s): `%s` · bundle `%s` · signed=%s" % (
                a.get("kind"), a.get("path"), a.get("bundleID") or "-",
                json.dumps(a.get("signed"))))
        L.append("- Log: `%s` (exit %s)" % (en["log"], en["code"]))
        L.append("")
        L.append("| seq | sự kiện | phase | chi tiết |")
        L.append("|---|---|---|---|")
        for e in en["events"]:
            if "raw" in e:
                L.append("| - | raw | | `%s` |" % e["raw"][:200].replace("|", "\\|"))
                continue
            detail = e.get("detail") or e.get("message") or e.get("path") or e.get("code") or ""
            if e.get("type") == "transform":
                detail = "%s → %s (%s)" % (e.get("id"), e.get("status"), e.get("file"))
            elif e.get("type") == "artifact":
                detail = "%s: %s" % (e.get("kind"), e.get("path"))
            elif e.get("type") == "result":
                detail = "ok=%s counts=%s" % (json.dumps(e.get("ok")),
                                               json.dumps(e.get("counts", {})))
            L.append("| %s | %s | %s | %s |" % (
                e.get("seq", "-"), e.get("type", "?"), e.get("phase", "-"),
                str(detail)[:300].replace("|", "\\|")))
        L.append("")
        raw = [e["raw"] if "raw" in e else json.dumps(e, ensure_ascii=False)
               for e in en["events"]]
        L.append("<details><summary>Quá trình — log thô (%d dòng)</summary>" % len(raw))
        L.append("")
        L.append("```jsonl")
        if len(raw) > RAW_CAP:
            for line in raw[:RAW_CAP // 2]:
                L.append(line)
            L.append("… (%d dòng giữa bị ẩn) …" % (len(raw) - RAW_CAP))
            for line in raw[-(RAW_CAP // 2):]:
                L.append(line)
        else:
            for line in raw:
                L.append(line)
        L.append("```")
        L.append("")
        L.append("</details>")
        L.append("")

with open(out_path, "w") as fh:
    fh.write("\n".join(L) + "\n")
print("== reports: %s (%d run)" % (out_path, run_count))
sys.exit(0)
PY
}

BT_ROOT="$ROOT/.build/batch-test"
if [ "$STATS_ONLY" = 1 ] && [ -n "$STATS_DIR" ]; then
  echo "--stats-only and --stats-dir are mutually exclusive" >&2; exit 2
fi
if [ "$REPORTS_ONLY" = 1 ] && [ -n "$REPORTS_DIR" ]; then
  echo "--reports-only and --reports-dir are mutually exclusive" >&2; exit 2
fi
ONLY_DONE=0
if [ "$STATS_ONLY" = 1 ]; then
  [ -d "$BT_ROOT" ] || { echo "no runs yet under $BT_ROOT" >&2; exit 2; }
  write_stats "$BT_ROOT/STATS.md" all "" "$BT_ROOT"; ONLY_DONE=1
fi
if [ -n "$STATS_DIR" ]; then
  [ -d "$STATS_DIR" ] || { echo "no such run dir: $STATS_DIR" >&2; exit 2; }
  write_stats "$STATS_DIR/STATS.md" single "$STATS_DIR" ""; ONLY_DONE=1
fi
if [ "$REPORTS_ONLY" = 1 ]; then
  [ -d "$BT_ROOT" ] || { echo "no runs yet under $BT_ROOT" >&2; exit 2; }
  write_reports "$BT_ROOT/REPORTS.md" all "" "$BT_ROOT"; ONLY_DONE=1
fi
if [ -n "$REPORTS_DIR" ]; then
  [ -d "$REPORTS_DIR" ] || { echo "no such run dir: $REPORTS_DIR" >&2; exit 2; }
  write_reports "$REPORTS_DIR/REPORTS.md" single "$REPORTS_DIR" ""; ONLY_DONE=1
fi
[ "$ONLY_DONE" = 1 ] && exit 0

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
  # Name the archive after the version so the engine's log names it too.
  zip="$tmp/$(manifest_field "$src" version).zip"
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
  printf 'id\t%s\nname\t%s\nversion\t%s\nsrc\t%s\n' \
    "$id" "$(manifest_field "$src" name)" "$(manifest_field "$src" version)" "$src" >"$log.meta"
  printf '%-34s ' "$id $(manifest_field "$src" version)"
  summarize_one "$log"
}
export -f run_one summarize_one manifest_field sanitize
export RUN_DIR JOBS

if [ "$DRY_RUN" = 1 ]; then
  echo "would convert ${#PICKED[@]} of ${#CANDIDATES[@]} installed extensions (run dir $RUN_DIR):"
  for src in "${PICKED[@]}"; do
    id="$(basename "$(dirname "$src")")"
    printf '  %s  %s %s\n    %s\n    https://chromewebstore.google.com/detail/%s\n' \
      "$id" "$(manifest_field "$src" name)" "$(manifest_field "$src" version)" "$src" "$id"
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

# The two follow-along files, rewritten after every run (covering every run dir):
# REPORTS.md is the detailed per-extension report, STATS.md the aggregate stats.
# Exit 0 only when every extension of this run passed (write_stats decides).
write_reports "$BT_ROOT/REPORTS.md" run "$RUN_DIR" "$BT_ROOT"
write_stats "$BT_ROOT/STATS.md" run "$RUN_DIR" "$BT_ROOT"
