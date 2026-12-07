#!/bin/sh
# Speaks the JSONL contract: one phase event per line, then exits 0.
echo '{"v":1,"seq":1,"type":"phase","phase":"reading","detail":"→ Extracting demo.zip"}'
echo '{"v":1,"seq":2,"type":"phase","phase":"staging"}'
exit 0
