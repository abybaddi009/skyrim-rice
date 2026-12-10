#!/usr/bin/env bash
# Region/full/save screenshots with a themed notification.
set -euo pipefail

notify() {
    command -v notify-send >/dev/null 2>&1 || return 0
    notify-send -a "Skyrim rice" -i camera-photo -t 1800 "$1" "$2"
}

command -v grim >/dev/null 2>&1 || {
    notify "SCREENSHOT" "grim is not installed"
    exit 1
}

case "${1:-region}" in
    region)
        command -v slurp >/dev/null 2>&1 || {
            notify "SCREENSHOT" "slurp is not installed"
            exit 1
        }
        geometry="$(slurp)" || exit 0
        tmp="$(mktemp --suffix=.png)"
        grim -g "$geometry" "$tmp"
        command -v wl-copy >/dev/null 2>&1 && wl-copy < "$tmp"
        rm -f "$tmp"
        notify "SCREENSHOT" "Region copied to clipboard"
        ;;
    full)
        if command -v wl-copy >/dev/null 2>&1; then
            grim - | wl-copy
            notify "SCREENSHOT" "Screen copied to clipboard"
        else
            dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
            mkdir -p "$dir"
            file="$dir/Screenshot_$(date +%Y%m%d_%H%M%S).png"
            grim "$file"
            notify "SCREENSHOT" "$file"
        fi
        ;;
    save)
        dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
        mkdir -p "$dir"
        file="$dir/Screenshot_$(date +%Y%m%d_%H%M%S).png"
        grim "$file"
        notify "SCREENSHOT" "$file"
        ;;
    *)
        echo "usage: $0 [region|full|save]" >&2
        exit 2
        ;;
esac
