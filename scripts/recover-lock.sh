#!/usr/bin/env bash
# Restart the session lock with a clean input state.
#
# Bound to SUPER+SHIFT+L with locked = true, so it works while the screen is
# locked. A killed hyprlock leaves Hyprland's session lock held; the lock is
# cleared here before the new instance starts. Use this after a VT switch
# leaves the password input in a bad state, or when the lock process died.
set -uo pipefail

if pgrep -x hyprlock >/dev/null 2>&1; then
    pkill -x hyprlock 2>/dev/null || true
    for _ in {1..20}; do
        pgrep -x hyprlock >/dev/null 2>&1 || break
        sleep 0.1
    done
    pkill -9 -x hyprlock 2>/dev/null || true
    sleep 0.3
fi

timeout 2 hyprctl eval 'hl.clear_crashed_lockscreen()' >/dev/null 2>&1 || true
exec hyprlock
