#!/bin/bash
# Gate: every String(localized:) LITERAL in Sources/ must have an entry in
# Resources/Localization/vi.lproj/Localizable.strings. The copy-table check
# (gen-copy.py --check) only covers the copy() pipeline, so a literal added to
# source without its vi entry used to ship raw English to Vietnamese users with
# no test noticing (that is how the run-timeout message went missing).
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
import pathlib
import re
import sys

root = pathlib.Path(".")
sources = sorted((root / "Sources").rglob("*.swift"))
strings_path = root / "Resources/Localization/vi.lproj/Localizable.strings"

# A Swift string literal body: "..." with \" and \\ escapes.
literal_re = re.compile(r'String\(localized:\s*"((?:[^"\\]|\\.)*)"')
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
    sys.exit(1)
print("ok: every String(localized:) literal has a vi entry")
PY
