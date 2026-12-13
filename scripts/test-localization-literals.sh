#!/bin/bash
# Gate: every localization key written as a LITERAL in Sources/ must resolve.
# Two pipelines, one failure mode — a key with no entry renders as itself:
#   1. every String(localized:) literal needs an entry in
#      Resources/Localization/vi.lproj/Localizable.strings;
#   2. every copy("…") / T("…") / CopyText("…") literal key needs a definition in
#      Resources/Localization/copy/*.json, which gen-copy.py turns into the
#      Copy.strings / CopyAgent.strings tables.
# Neither used to be checked: gen-copy.py --check only proves the generated
# tables match their JSON source, so a literal added to source without its vi
# entry shipped raw English to Vietnamese users with no test noticing (that is
# how the run-timeout message went missing), and a mistyped copy() key ships a
# dotted key on screen, because `copy` falls back to the key.
#
# Interpolations are compared by shape, not by format specifier: a Swift
# \(x) becomes %@ (or %lld for Int) in the .strings key, so both sides are
# tokenized (\(...) and %... format specifiers both become a placeholder) before
# comparing. English needs no table: the literal IS the en key.
#
# Usage: scripts/test-localization-literals.sh   (exits non-zero listing misses)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

python3 -I - <<'PY'
import json
import pathlib
import re
import sys

root = pathlib.Path(".")
sources = sorted((root / "Sources").rglob("*.swift"))
strings_path = root / "Resources/Localization/vi.lproj/Localizable.strings"
copy_dir = root / "Resources/Localization/copy"

# A Swift string literal body: "..." with \" and \\ escapes.
literal_re = re.compile(r'String\(localized:\s*"((?:[^"\\]|\\.)*)"')
# A copy-table lookup whose key is written out: copy("…"), T("…"), CopyText("…").
# The lookbehind and the leading-character class keep a member call (`.copy(`) or
# a longer name (`copyStore(`) out, and a definition (`func copy(_ key`) is not a
# literal call at all.
copy_call_re = re.compile(r'(?<![\w.])(?:copy|T|CopyText)\(\s*"((?:[^"\\]|\\.)*)"')
# Swift interpolation inside the literal body (one level of nested parens,
# e.g. \(Int(seconds))).
interp_re = re.compile(r"\\\((?:[^()]|\([^()]*\))*\)")
# A .strings entry key: "key" = "value";
entry_re = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=')
# C format specifier as written in .strings keys: %@, %lld, %d, %1$@, %%.2f …
format_re = re.compile(r"%(\d+\$)?[#0\- +]*(\d+|\*)?(\.\d+|\.\*)?(hh|h|ll|l|q)?[diouxXeEfgGaAcCsSp@]")

def tokenize(text):
    return format_re.sub("\x01", interp_re.sub("\x01", text))

def unescape(body):
    # Swift escapes we actually use in these literals.
    return (body.replace('\\"', '"').replace("\\\\", "\\")
                .replace("\\n", "\n").replace("\\t", "\t"))

keys = set()
for line in strings_path.read_text(encoding="utf-8").splitlines():
    m = entry_re.match(line)
    if m:
        keys.add(tokenize(unescape(m.group(1))))

missing = []
total = 0
for path in sources:
    text = path.read_text(encoding="utf-8")
    for lineno, line in enumerate(text.splitlines(), 1):
        for m in literal_re.finditer(line):
            total += 1
            token = tokenize(unescape(m.group(1)))
            if token not in keys:
                missing.append(f"{path}:{lineno}: {m.group(1)[:100]}")

print(f"scanned {total} String(localized:) literals in {len(sources)} files; "
      f"{len(keys)} vi keys")
if missing:
    print(f"MISSING vi entries for {len(missing)} literals:", file=sys.stderr)
    for item in missing:
        print(f"  {item}", file=sys.stderr)
else:
    print("ok: every String(localized:) literal has a vi entry")

# The copy pipeline's literals. `copy` returns the key when no table defines it,
# so a mistyped key is the key itself on screen — the same visible failure as a
# missing vi entry, from the other table.
copy_keys = set()
for path in sorted(copy_dir.glob("*.json")):
    try:
        copy_keys |= set(json.loads(path.read_text(encoding="utf-8")))
    except (OSError, json.JSONDecodeError) as error:
        print(f"cannot read {path}: {error}", file=sys.stderr)
        sys.exit(1)

def commented(line):
    return line.lstrip().startswith(("//", "/*", "*"))

missing_calls = []
calls = 0
interpolated = 0
for path in sources:
    text = path.read_text(encoding="utf-8")
    for lineno, line in enumerate(text.splitlines(), 1):
        if commented(line):
            continue
        for m in copy_call_re.finditer(line):
            body = m.group(1)
            if "\\(" in body:
                # The key is built at the call site; the provider owns that test
                # (DropRejectionTests pins every case of its own table).
                interpolated += 1
                continue
            calls += 1
            key = unescape(body)
            if key not in copy_keys:
                missing_calls.append(f"{path}:{lineno}: {key[:100]}")

print(f"scanned {calls} copy() literals in {len(sources)} files; "
      f"{len(copy_keys)} copy keys"
      + (f"; {interpolated} built by interpolation" if interpolated else ""))
if missing_calls:
    print(f"MISSING copy entries for {len(missing_calls)} keys:", file=sys.stderr)
    for item in missing_calls:
        print(f"  {item}", file=sys.stderr)
else:
    print("ok: every copy() literal has an entry in the copy JSON")

if missing or missing_calls:
    sys.exit(1)
PY
