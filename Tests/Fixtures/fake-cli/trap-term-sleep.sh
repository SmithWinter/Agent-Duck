#!/bin/sh
# Traps SIGTERM and leaves a long sleep running as a child in the same process
# group. A stop must take the sleep down with the shell.
trap 'exit 143' TERM
sleep 600 &
echo "ready"
wait
