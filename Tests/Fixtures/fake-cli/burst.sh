#!/bin/sh
# Prints a long burst of lines and exits at once. The last line mirrors the CLI's
# install marker, so a test can check that it survives the exit race.
i=1
while [ "$i" -le 10000 ]; do
  echo "line $i"
  i=$((i + 1))
done
echo "Installed → /tmp/x"
