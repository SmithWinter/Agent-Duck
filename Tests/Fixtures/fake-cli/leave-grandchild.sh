#!/bin/sh
# Exits at once, leaving a sleep in the same process group that holds stdout open.
# The run must finish after the pipe grace period, and the group must not survive it.
sleep 600 &
echo "done"
