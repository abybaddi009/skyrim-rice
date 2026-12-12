#!/usr/bin/env bash
# THE ATLAS OF HOLDS - floating wallpaper picker for the Skyrim rice.
set -u
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
PICKER="$CONFIG_HOME/skyrim-rice/scripts/wallpicker.py"
if ! command -v python3 >/dev/null 2>&1; then
    command -v notify-send >/dev/null 2>&1 &&
        notify-send "Skyrim rice" "The wallpaper atlas needs python3"
    exit 1
fi
exec env GDK_BACKEND=wayland python3 "$PICKER" "$@"
