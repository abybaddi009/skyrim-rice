#!/usr/bin/env bash
# Lock-screen caps lock cue: prints the marker only while Caps Lock is active.
#
# Hyprland drives the keyboard's caps lock LED from its XKB state, so the LED
# stays live while the session is locked. Keyboards without an LED fall back
# to the compositor's own keyboard state.
set -euo pipefail

shopt -s nullglob
leds=(/sys/class/leds/*::capslock/brightness)
for led in "${leds[@]}"; do
    lit=$(<"$led")
    if [ "$lit" = 1 ]; then
        printf '%s' 'CAPS LOCK'
        exit 0
    fi
done

# No caps lock LED on this keyboard: ask Hyprland instead.
[ ${#leds[@]} -eq 0 ] || exit 0
command -v hyprctl >/dev/null 2>&1 || exit 0
command -v jq >/dev/null 2>&1 || exit 0
if hyprctl devices -j 2>/dev/null | jq -e 'any(.keyboards[]; .capsLock)' >/dev/null 2>&1; then
    printf '%s' 'CAPS LOCK'
fi
