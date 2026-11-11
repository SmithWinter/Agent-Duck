#!/bin/bash
# Exercises the appcast writer in scripts/release.sh against fixture feeds, with no
# build and no publish. The writer decides where a new item lands in a feed, and an
# official release now writes the same item into two feeds, so it is checked on its
# own rather than through a release run.
#
# Usage: scripts/test-appcast-insert.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# release.sh without its driver, so its functions can be called on their own. The
# driver is the bare `preflight` line at the end of the file.
sed '/^preflight$/,$d' "$ROOT/scripts/release.sh" >"$WORK/release-lib.sh"
grep -q '^insert_appcast_item()' "$WORK/release-lib.sh" \
  || fail "release.sh no longer defines insert_appcast_item()"
# A version and --dry-run satisfy the argument parsing the sourced file runs on the
# way to its function definitions.
# shellcheck disable=SC1090
source "$WORK/release-lib.sh" 9.9.9 --dry-run
# The sourced file installs its own EXIT trap; this one keeps the fixtures around
# only as long as the test needs them.
trap 'rm -rf "$WORK" "${TMP:-}"' EXIT

# A feed with one item, and the item a release would add.
cat >"$WORK/appcast.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
    <channel>
        <title>Fixture Changelog</title>
        <item>
            <title>Version 1.0.0</title>
            <sparkle:version>1.0.0</sparkle:version>
            <sparkle:shortVersionString>1.0.0</sparkle:shortVersionString>
        </item>
    </channel>
</rss>
EOF

cat >"$WORK/item.xml" <<'EOF'
        <item>
            <title>Version 2.0.0</title>
            <sparkle:version>2.0.0</sparkle:version>
            <sparkle:shortVersionString>2.0.0</sparkle:shortVersionString>
            <enclosure url="https://example.com/Agent-Duck-2.0.0.dmg" sparkle:edSignature="sig" length="1" type="application/octet-stream" />
        </item>
EOF

# The new item goes first: Sparkle reads the feed top down and offers the newest
# build it finds.
insert_appcast_item "$WORK/appcast.xml" "$WORK/item.xml" "$WORK/out.xml"
xmllint --noout "$WORK/out.xml" || fail "the written feed is not well-formed"
[ "$(grep -c '<item>' "$WORK/out.xml")" = 2 ] || fail "expected two items in the written feed"
first="$(grep -m1 '<sparkle:version>' "$WORK/out.xml")"
case "$first" in
  *'<sparkle:version>2.0.0</sparkle:version>'*) ;;
  *) fail "the new item is not the first item: $first" ;;
esac
grep -qF 'sparkle:edSignature="sig"' "$WORK/out.xml" || fail "the enclosure signature was dropped"

# An official release writes the same item into both feeds, so the two files must
# come out byte-identical when they start identical.
cp "$WORK/appcast.xml" "$WORK/appcast-beta.xml"
insert_appcast_item "$WORK/appcast-beta.xml" "$WORK/item.xml" "$WORK/out-beta.xml"
cmp -s "$WORK/out.xml" "$WORK/out-beta.xml" \
  || fail "the same item written into two feeds produced different files"

# A feed with no item yet still receives one, inside its channel.
cat >"$WORK/empty.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
    <channel>
        <title>Fixture Changelog</title>
    </channel>
</rss>
EOF
insert_appcast_item "$WORK/empty.xml" "$WORK/item.xml" "$WORK/empty-out.xml"
xmllint --noout "$WORK/empty-out.xml" || fail "the written empty feed is not well-formed"
awk '/<\/channel>/ { exit } /<sparkle:version>2\.0\.0</ { found = 1 } END { exit !found }' "$WORK/empty-out.xml" \
  || fail "the item did not land inside the channel of an empty feed"

# The build number a feed already carries is what preflight compares against, so the
# reader has to pick the newest one out of a feed that lists several.
cat >"$WORK/many.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
    <channel>
        <title>Fixture Changelog</title>
        <item><sparkle:version>2.0.4</sparkle:version></item>
        <item><sparkle:version>2.0.10</sparkle:version></item>
        <item><sparkle:version>2.0.8</sparkle:version></item>
    </channel>
</rss>
EOF
[ "$(newest_build "$WORK/many.xml")" = 2.0.10 ] \
  || fail "newest_build did not pick 2.0.10 out of the feed: $(newest_build "$WORK/many.xml")"
[ -z "$(newest_build "$WORK/empty.xml")" ] || fail "newest_build found a build in an empty feed"

printf 'ok: appcast writer\n'
