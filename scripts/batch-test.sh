#!/bin/bash
# Batch conversion test: pick N random REAL extensions from the Chrome Web Store,
# download each one as a .crx, convert it to Safari with the native engine, and
# follow every run's log. (--local switches back to the extensions installed in
# the local Chrome profile instead.)
#
# Usage: scripts/batch-test.sh [-n COUNT] [-j JOBS] [-s SEED] [--install] [--dry-run] [--local] [--chrome-dir DIR]
#                            [--stats-only] [--stats-dir DIR]
#   -n COUNT        how many random extensions to pick (default 10)
#   -j JOBS         conversions in parallel (default 1; only the xcode packaging
#                   route spawns xcodebuild, and with JOBS>1 the logs are not
#                   streamed, only saved)
#   -s SEED         seed for the random pick, to reproduce a selection
#   --install       pass --install to the engine (lands each .app in /Applications;
#                   off by default so a test never touches the real install location)
#   --packaging MODE  pass --packaging MODE to the engine: "template" (its
#                   default, assembles from the prebuilt host template, no Xcode
#                   needed) or "xcode" (builds with xcodebuild)
#   --host-template DIR  pass --host-template DIR; only meaningful with
#                   --packaging template, and defaults to the staged template in
#                   Resources/engine/host-template when that exists (a `swift
#                   build` binary has no template beside it)
#   --dry-run       only list the picked extensions, convert nothing, build nothing
#   --local         do NOT use the store: pick from the extensions installed in
#                   the local Chrome profile instead (the old behaviour)
#   --chrome-dir    Chrome root to read profiles from (only with --local)
#                   (default: ~/Library/Application Support/Google/Chrome)
#   --from-store    explicit no-op; the store is the default source
#   --ids ID,ID,... convert these specific store ids instead of a random pick
#                   (re-test a fixed extension after an engine fix)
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
PACKAGING=""
HOST_TEMPLATE=""
DRY_RUN=0
FROM_STORE=1
IDS=""
IDS_SET=0
CHROME_ROOT="$HOME/Library/Application Support/Google/Chrome"

usage() { sed -n '2,/^set -euo pipefail$/p' "$0" | sed '$d'; }
while [ $# -gt 0 ]; do
  case "$1" in
    -n) COUNT="$2"; shift 2 ;;
    -j) JOBS="$2"; shift 2 ;;
    -s) SEED="$2"; shift 2 ;;
    --install) INSTALL=1; shift ;;
    --packaging) PACKAGING="$2"; shift 2 ;;
    --host-template) HOST_TEMPLATE="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --chrome-dir) CHROME_ROOT="$2"; shift 2 ;;
    --local) FROM_STORE=0; shift ;;
    --from-store) FROM_STORE=1; shift ;;
    --ids) IDS="$2"; IDS_SET=1; shift 2 ;;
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
case "$PACKAGING" in
  ""|xcode|template) ;;
  *) echo "--packaging takes xcode or template, not: $PACKAGING" >&2; exit 2 ;;
esac
# --ids was given but empty: do NOT silently fall back to a random store pick.
if [ "$IDS_SET" = 1 ] && [ -z "$IDS" ]; then
  echo "--ids needs at least one store id" >&2; exit 2
fi

# write_stats <out.md> <run|all|single> <run_dir> <bt_root> — writes the one stats
# file (markdown) over the given run dirs. mode "run" also rewrites the fresh
# run's summary.tsv and exits 1 when anything in that run did not pass.
write_stats() {
  python3 -I - "$@" <<'PY'
import json, os, sys, datetime

out_path, mode, run_dir, bt_root = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

def resolve_store_name(meta):
    # Store-mode logs may carry a raw __MSG_xxx__ name (or no name at all when
    # the run was interrupted before .meta was written) while the downloaded
    # .crx is still next to them; resolve the name via the CRX's _locales.
    name = meta.get("name", "")
    src = meta.get("src", "")
    if src.endswith(".crx") and os.path.exists(src) and (not name or name.startswith("__MSG_")):
        try:
            import zipfile
            z = zipfile.ZipFile(src)
            m = json.loads(z.read("manifest.json"))
            if not name:
                name = m.get("name", "")
            if name.startswith("__MSG_") and name.endswith("__"):
                key = name[6:-2]
                for cand in [m.get("default_locale"), "en"]:
                    if not cand:
                        continue
                    try:
                        msgs = json.loads(z.read("_locales/%s/messages.json" % cand))
                    except KeyError:
                        continue
                    v = msgs.get(key, {}).get("message")
                    if v:
                        return v
                return key
            return name
        except Exception:
            return name
    return name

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
        if not meta.get("src"):
            # Interrupted store-mode runs never wrote .meta; the downloaded CRX
            # still sits in <run>/store/<id>.crx.
            guess = os.path.join(rd, "store", rid + ".crx")
            if os.path.exists(guess):
                meta["src"] = guess
                meta["via"] = "store"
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
        if not version and meta.get("src", "").endswith(".crx") and os.path.exists(meta["src"]):
            try:
                import zipfile
                version = json.loads(zipfile.ZipFile(meta["src"]).read("manifest.json")).get("version") or "?"
            except Exception:
                pass
        if not version:
            version = "?"
        row = dict(run=os.path.basename(rd.rstrip("/")), log=name, id=rid,
                   name=resolve_store_name(meta) or shown, version=version,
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
# The exit code answers for the run that just finished, not for the history
# behind it: an ERROR from an older run in the same root must not fail a run
# that passed. STATS.md keeps covering every run.
cur = ([r for r in rows if r["run"] == os.path.basename(run_dir.rstrip("/"))]
       if mode == "run" and run_dir else [])
cur_passed = sum(1 for r in cur if r["verdict"] == "PASS")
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
if mode == "run" and run_dir:
    print("   run hiện tại: %d/%d passed" % (cur_passed, len(cur)))
sys.exit(1 if mode == "run" and cur_passed != len(cur) else 0)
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

def resolve_store_name(meta):
    # Store-mode logs may carry a raw __MSG_xxx__ name (or no name at all when
    # the run was interrupted before .meta was written) while the downloaded
    # .crx is still next to them; resolve the name via the CRX's _locales.
    name = meta.get("name", "")
    src = meta.get("src", "")
    if src.endswith(".crx") and os.path.exists(src) and (not name or name.startswith("__MSG_")):
        try:
            import zipfile
            z = zipfile.ZipFile(src)
            m = json.loads(z.read("manifest.json"))
            if not name:
                name = m.get("name", "")
            if name.startswith("__MSG_") and name.endswith("__"):
                key = name[6:-2]
                for cand in [m.get("default_locale"), "en"]:
                    if not cand:
                        continue
                    try:
                        msgs = json.loads(z.read("_locales/%s/messages.json" % cand))
                    except KeyError:
                        continue
                    v = msgs.get(key, {}).get("message")
                    if v:
                        return v
                return key
            return name
        except Exception:
            return name
    return name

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
        meta = meta_of(log)
        if not meta.get("src"):
            # Interrupted store-mode runs never wrote .meta; the downloaded CRX
            # still sits in <run>/store/<id>.crx.
            guess = os.path.join(rd, "store", rid + ".crx")
            if os.path.exists(guess):
                meta["src"] = guess
                meta["via"] = "store"
        if not version and meta.get("src", "").endswith(".crx") and os.path.exists(meta["src"]):
            try:
                import zipfile
                version = json.loads(zipfile.ZipFile(meta["src"]).read("manifest.json")).get("version") or "?"
            except Exception:
                pass
        entries.append(dict(log=log, meta=meta, code=code, events=events,
                            result=result, error=error, artifacts=artifacts,
                            id=rid, shown=shown, version=version or "?"))
    if not entries:
        continue
    run_count += 1
    via_store = any(en["meta"].get("via") == "store" for en in entries)
    L.append("## Lần test %s — %d extension%s" % (
        run_id, len(entries),
        " — từ Chrome Web Store" if via_store else " — từ Chrome profile (local)"))
    L.append("")
    for en in entries:
        meta = en["meta"]
        result, error = en["result"], en["error"]
        name = resolve_store_name(meta) or en["shown"]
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
        if meta.get("via") == "store":
            L.append("- Đầu vào: `%s` (CRX tải từ Chrome Web Store, giữ trong run dir)"
                     % (meta.get("src") or "(tải thất bại, không có file)"))
        else:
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

# --- Chrome Web Store mode -------------------------------------------------
# ids_from_html reads store HTML on stdin and prints the unique extension ids
# (32 chars a-p) found in /detail/<slug>/<id> links. Pure, so the smoke test
# can feed it a fixture without network.
ids_from_html() {
  grep -o '/detail/[a-zA-Z0-9_%.-]*/[A-Pa-p]\{32\}' \
    | sed 's|.*/detail/[^/]*/||' | tr 'A-P' 'a-p' | sort -u
}

STORE_UA='Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'
STORE_PAGES=(
  'https://chromewebstore.google.com/category/extensions'
  'https://chromewebstore.google.com/search?q=ad%20blocker'
  'https://chromewebstore.google.com/search?q=password%20manager'
  'https://chromewebstore.google.com/search?q=vpn'
  'https://chromewebstore.google.com/search?q=translator'
  'https://chromewebstore.google.com/search?q=dark%20mode'
  'https://chromewebstore.google.com/search?q=grammar%20checker'
  'https://chromewebstore.google.com/search?q=shopping%20coupon'
  'https://chromewebstore.google.com/search?q=screenshot'
  'https://chromewebstore.google.com/search?q=note%20taking'
)

store_ids() { # store_ids — list real extension ids from the Chrome Web Store
  local page
  for page in "${STORE_PAGES[@]}"; do
    curl -sL --max-time 30 -A "$STORE_UA" "$page" 2>/dev/null || true
  done | ids_from_html
}

# download_crx <id> <out.crx> — fetch the extension's CRX via the update2
# endpoint; fails (exit 1) when the store has no download for the id (204/302
# without a Cr24 body, e.g. delisted MV2 extensions).
download_crx() {
  local id="$1" out="$2" code size magic
  code="$(curl -sL --max-time 120 -A "$STORE_UA" -o "$out" \
    -w '%{http_code}' "https://clients2.google.com/service/update2/crx?response=redirect&prodversion=131.0.0.0&acceptformat=crx2,crx3&x=id%3D${id}%26uc")" \
    || return 1
  size="$(wc -c <"$out" | tr -d ' ')"
  magic="$(head -c 4 "$out" | od -An -c | tr -d ' \n')"
  [ "$code" = 200 ] && [ "$size" -gt 100 ] && [ "$magic" = "Cr24" -o "$magic" = "Cr23" ] || {
    rm -f "$out"; return 1; }
}

# crx_meta <crx> — prints "name<TAB>version" from the CRX's manifest.json,
# resolving __MSG_xxx__ placeholders via _locales (default_locale, then en).
# python zipfile reads a CRX directly (the header up front is tolerated; the
# EOCD is found from the end) without unpacking.
crx_meta() {
  python3 -I -c '
import json, sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
m = json.loads(z.read("manifest.json"))
def resolve(key):
    if not (isinstance(key, str) and key.startswith("__MSG_") and key.endswith("__")):
        return key
    name = key[6:-2]
    locales = [m.get("default_locale"), "en"]
    for cand in locales:
        if not cand:
            continue
        try:
            msgs = json.loads(z.read("_locales/%s/messages.json" % cand))
        except KeyError:
            continue
        v = msgs.get(name, {}).get("message")
        if v:
            return v
    return name
print("%s\t%s" % (resolve(m.get("name", "?")), m.get("version", "?")))
' "$1" 2>/dev/null || printf '?\t?'
}

# Every profile's installed extensions live unpacked at
# <profile>/Extensions/<id>/<version>/manifest.json; each picked folder is zipped
# on the fly before the engine run, since the engine takes archives only.
# bash 3.2 (macOS) has no mapfile; read into the array line by line.
CANDIDATES=()
if [ -n "$IDS" ]; then
  [ "$FROM_STORE" = 1 ] || { echo "--ids needs the store source (drop --local)" >&2; exit 2; }
  IFS=',' read -ra _ids <<< "$IDS"
  for id in "${_ids[@]}"; do
    id="$(printf '%s' "$id" | tr -d '[:space:]' | tr 'A-P' 'a-p')"
    [[ "$id" =~ ^[a-p]{32}$ ]] || { echo "not a store id: $id" >&2; exit 2; }
    CANDIDATES+=("$id")
  done
elif [ "$FROM_STORE" = 1 ]; then
  while IFS= read -r line; do CANDIDATES+=("$line"); done < <(store_ids)
  if [ "${#CANDIDATES[@]}" -eq 0 ]; then
    echo "could not list any extensions from the Chrome Web Store (network?)" >&2
    exit 2
  fi
else
  while IFS= read -r line; do CANDIDATES+=("$line"); done < <(find "$CHROME_ROOT" -type f -path '*/Extensions/*/*/manifest.json' -print 2>/dev/null \
    | sed 's|/manifest.json$||' | sort -u)
  if [ "${#CANDIDATES[@]}" -eq 0 ]; then
    echo "no installed Chrome extensions found under $CHROME_ROOT" >&2
    exit 2
  fi
fi

# Pick COUNT at random (python3, not shuf, so -s can make the pick reproducible).
# --ids skips the pick entirely: the given ids are the selection.
PICKED=()
if [ -n "$IDS" ]; then
  while IFS= read -r line; do PICKED+=("$line"); done < <(printf '%s\n' "${CANDIDATES[@]}")
else
  while IFS= read -r line; do PICKED+=("$line"); done < <(python3 -I - "$COUNT" "$SEED" "${CANDIDATES[@]}" <<'PY'
import random, sys
count, seed, candidates = int(sys.argv[1]), sys.argv[2], sys.argv[3:]
if seed:
    random.seed(int(seed))
for path in random.sample(candidates, min(count, len(candidates))):
    print(path)
PY
)
fi

manifest_field() { # manifest_field <dir> <key>
  python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2], "?"))' \
    "$1/manifest.json" "$2" 2>/dev/null || echo '?'
}

sanitize() { printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '_'; }

RUN_DIR="$ROOT/.build/batch-test/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$RUN_DIR"
EXTRA_ARGS=()
[ "$INSTALL" = 1 ] && EXTRA_ARGS+=(--install)
if [ -n "$PACKAGING" ]; then
  EXTRA_ARGS+=(--packaging "$PACKAGING")
fi
# The engine finds the template beside its own binary, which is where the app
# build stages it. A binary from `swift build` has none beside it, so point at the
# staged copy rather than making every template run spell out the same path. No
# flag means the template route, which is the default packaging.
if [ "$PACKAGING" != "xcode" ] && [ -z "$HOST_TEMPLATE" ] \
   && [ -d "$ROOT/Resources/engine/host-template" ]; then
  HOST_TEMPLATE="$ROOT/Resources/engine/host-template"
fi
if [ -n "$HOST_TEMPLATE" ]; then
  EXTRA_ARGS+=(--host-template "$HOST_TEMPLATE")
fi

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

run_one() { # run_one <version-dir | store-id> [engine flags...]
  local src="$1"
  # The extra engine flags arrive as arguments, not through the environment: a
  # bash array cannot be exported, so an exported EXTRA_ARGS reaches a child of
  # xargs empty and `--install` (or `--packaging`) would be silently dropped.
  shift
  local id name version archive log tmp code=0
  if [ "$FROM_STORE" = 1 ]; then
    # Store mode: download the real .crx once, keep it in the run dir so the
    # report can point at the exact downloaded file, and convert it directly.
    id="$src"
    archive="$RUN_DIR/store/$id.crx"
    if ! download_crx "$id" "$archive"; then
      name='?'; version='?'
      log="$RUN_DIR/${id}-${name}.jsonl"
      printf '{"v":1,"seq":1,"type":"error","phase":"downloading","code":"STORE_DOWNLOAD_FAILED","message":"the Chrome Web Store returned no CRX for this id (delisted or MV2-blocked)","detail":"%s","blocking":true}\n' \
        "$id" >"$log"
      printf '1\n' >"$log.exit"
      printf 'id\t%s\nname\t%s\nversion\t%s\nsrc\t%s\nvia\tstore\n' \
        "$id" "$name" "$version" "https://chromewebstore.google.com/detail/$id" >"$log.meta"
      printf '%-34s ' "$id $version"
      summarize_one "$log"
      return
    fi
    meta_line="$(crx_meta "$archive")"
    name="$(sanitize "${meta_line%%$'\t'*}")"
    version="${meta_line#*$'\t'}"
    log="$RUN_DIR/${id}-${name}.jsonl"
  else
    id="$(basename "$(dirname "$src")")"
    name="$(sanitize "$(manifest_field "$src" name)")"
    version="$(manifest_field "$src" version)"
    log="$RUN_DIR/${id}-${name}.jsonl"
    # The engine takes archives, not folders: zip the unpacked Chrome extension
    # on the fly (manifest.json lands at the zip root, which the engine reads).
    tmp="$(mktemp -d)"
    # Name the archive after the version so the engine's log names it too.
    archive="$tmp/$version.zip"
    ( cd "$src" && zip -qr "$archive" . )
  fi
  if [ "$JOBS" = 1 ]; then
    # Stream the log so the run can be followed live, keeping the engine's exit code.
    "$BIN" "$archive" --contract-version 1 "$@" > >(tee "$log") 2>&1 || code=$?
  else
    "$BIN" "$archive" --contract-version 1 "$@" >"$log" 2>&1 || code=$?
  fi
  [ -n "${tmp:-}" ] && rm -rf "$tmp"
  printf '%s\n' "$code" >"$log.exit"
  if [ "$FROM_STORE" = 1 ]; then
    printf 'id\t%s\nname\t%s\nversion\t%s\nsrc\t%s\nvia\tstore\n' \
      "$id" "${meta_line%%$'\t'*}" "$version" "$archive" >"$log.meta"
  else
    printf 'id\t%s\nname\t%s\nversion\t%s\nsrc\t%s\n' \
      "$id" "$(manifest_field "$src" name)" "$version" "$src" >"$log.meta"
  fi
  printf '%-34s ' "$id $version"
  summarize_one "$log"
}
export -f run_one summarize_one manifest_field sanitize download_crx crx_meta
export RUN_DIR JOBS FROM_STORE

if [ "$DRY_RUN" = 1 ]; then
  if [ "$FROM_STORE" = 1 ]; then
    echo "would download and convert ${#PICKED[@]} of ${#CANDIDATES[@]} Chrome Web Store extensions (run dir $RUN_DIR):"
    for id in "${PICKED[@]}"; do
      printf '  %s\n    https://chromewebstore.google.com/detail/%s\n' "$id" "$id"
    done
  else
    echo "would convert ${#PICKED[@]} of ${#CANDIDATES[@]} installed extensions (run dir $RUN_DIR):"
    for src in "${PICKED[@]}"; do
      id="$(basename "$(dirname "$src")")"
      printf '  %s  %s %s\n    %s\n    https://chromewebstore.google.com/detail/%s\n' \
        "$id" "$(manifest_field "$src" name)" "$(manifest_field "$src" version)" "$src" "$id"
    done
  fi
  exit 0
fi

if [ -z "${BIN:-}" ]; then
  swift build --package-path Engine >/dev/null
  BIN="$(swift build --package-path Engine --show-bin-path)/vibeduck-engine"
fi
export BIN
[ -x "$BIN" ] || { echo "engine binary not found or not executable: $BIN" >&2; exit 2; }

echo "== batch test: ${#PICKED[@]} of ${#CANDIDATES[@]} extensions, jobs=$JOBS, engine=$BIN"
if [ -n "$PACKAGING" ]; then
  echo "== packaging: $PACKAGING${HOST_TEMPLATE:+, template $HOST_TEMPLATE}"
fi
echo "== logs: $RUN_DIR"
[ "$FROM_STORE" = 1 ] && mkdir -p "$RUN_DIR/store"
# The flags travel as arguments rather than as an exported array: bash cannot
# export an array, and a dropped `--packaging` would quietly convert on the other
# route and report it as the one that was asked for.
if [ ${#EXTRA_ARGS[@]} -gt 0 ]; then
  printf '%s\n' "${PICKED[@]}" \
    | xargs -P "$JOBS" -I{} bash -c 'run_one "$@"' _ {} "${EXTRA_ARGS[@]}"
else
  printf '%s\n' "${PICKED[@]}" | xargs -P "$JOBS" -I{} bash -c 'run_one "$@"' _ {}
fi

# The two follow-along files, rewritten after every run (covering every run dir):
# REPORTS.md is the detailed per-extension report, STATS.md the aggregate stats.
# Exit 0 only when every extension of this run passed (write_stats decides).
write_reports "$BT_ROOT/REPORTS.md" run "$RUN_DIR" "$BT_ROOT"
write_stats "$BT_ROOT/STATS.md" run "$RUN_DIR" "$BT_ROOT"
