#!/usr/bin/env bash
# Restart the Quickshell session lock with a clean input state.
#
# Bound to SUPER+SHIFT+L with locked = true, so it works while the screen is
# locked. A killed Quickshell leaves Hyprland's session lock held; clear the
# stale lock here, relaunch Quickshell, and ask it to lock again. Use this if
# the lock process died or the password input gets stuck after a VT switch.
set -uo pipefail

if pgrep -x quickshell >/dev/null 2>&1; then
    pkill -x quickshell 2>/dev/null || true
    for _ in {1..20}; do
        pgrep -x quickshell >/dev/null 2>&1 || break
        sleep 0.1
    done
    pkill -9 -x quickshell 2>/dev/null || true
    sleep 0.2
fi

timeout 2 hyprctl eval 'hl.clear_crashed_lockscreen()' >/dev/null 2>&1 || true

setsid quickshell >/dev/null 2>&1 &
for _ in {1..50}; do
    if qs ipc call skyrim lock >/dev/null 2>&1; then
        exit 0
    fi
    sleep 0.1
done
exit 0
