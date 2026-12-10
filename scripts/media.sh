#!/usr/bin/env bash
# Waybar media module: prints nothing when no player is active.
set -u

status=$(playerctl status 2>/dev/null) || exit 0
meta=$(playerctl metadata --format '{{artist}} · {{title}}' 2>/dev/null) || exit 0
[ -z "$meta" ] && exit 0

case "$status" in
    Playing) mark=">" ;;
    Paused)  mark="||" ;;
    *)       exit 0 ;;
esac

printf '%s %s\n' "$mark" "$meta"
