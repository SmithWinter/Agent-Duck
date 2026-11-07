#!/bin/sh
# Ignores SIGTERM. The ignore is inherited by the sleep it starts, so only the
# supervisor's SIGKILL escalation can stop the group.
trap '' TERM
sleep 600 &
echo "ready"
wait
