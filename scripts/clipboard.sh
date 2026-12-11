#!/usr/bin/env bash
# Clipboard history in the themed rofi journal. Requires cliphist + wl-clipboard.
set -euo pipefail

CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
case "${1:-show}" in
    show)
        for cmd in cliphist rofi wl-copy; do
            command -v "$cmd" >/dev/null 2>&1 || {
                command -v notify-send >/dev/null 2>&1 &&
                    notify-send -a "Skyrim rice" "CLIPBOARD" "$cmd is not installed"
                exit 1
            }
        done
        chosen="$(cliphist list | "$CONFIG/skyrim-rice/scripts/rofi-x11.sh" -dmenu -i -theme "$CONFIG/rofi/config.rasi" -p "CLIPBOARD")" || exit 0
        [ -n "$chosen" ] || exit 0
        printf '%s' "$chosen" | cliphist decode | wl-copy
        ;;
    clear)
        command -v cliphist >/dev/null 2>&1 || exit 1
        cliphist wipe
        command -v notify-send >/dev/null 2>&1 && notify-send -a "Skyrim rice" "CLIPBOARD" "History cleared"
        ;;
    store)
        command -v cliphist >/dev/null 2>&1 || exit 1
        cliphist store
        ;;
    watch)
        command -v wl-paste >/dev/null 2>&1 || exit 1
        command -v cliphist >/dev/null 2>&1 || exit 1
        exec wl-paste --watch cliphist store
        ;;
    *)
        echo "usage: $0 [show|clear|store|watch]" >&2
        exit 2
        ;;
esac
