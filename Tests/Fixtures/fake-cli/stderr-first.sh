#!/bin/sh
# Fills stderr well past a pipe buffer before writing anything to stdout. A reader
# that drains stdout first would block here forever.
head -c 65536 /dev/zero | tr '\0' 'e' >&2
echo "ok"
