#!/usr/bin/env bash
# Skyrim rice on-screen display: volume, microphone, brightness.
# All output goes through swaync; the fixed replace-id coalesces OSD updates.
set -euo pipefail

notify() {
    command -v notify-send >/dev/null 2>&1 || exit 0
    notify-send -a "Skyrim rice" -u low -t 1400 -r 9911 \
        -h string:x-canonical-private-synchronous:skyrim-osd "$1" "$2"
}

bar() {
    local pct="${1:-0}" filled i out=""
    filled=$(( pct / 10 ))
    (( filled > 10 )) && filled=10
    for ((i = 0; i < 10; i++)); do
        if (( i < filled )); then out+="█"; else out+="░"; fi
    done
    printf '%s' "$out"
}

volume() {
    command -v wpctl >/dev/null 2>&1 || { notify "VOLUME" "wpctl is not installed"; exit 0; }
    local muted vol pct
    muted="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ | grep -c MUTED || true)"
    vol="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ | awk '{print $2}')"
    pct="$(awk -v v="$vol" 'BEGIN { printf "%d", v * 100 }')"
    if (( muted > 0 )); then
        notify "VOLUME MUTED" "$(bar "$pct")"
    else
        notify "VOLUME ${pct}%" "$(bar "$pct")"
    fi
}

microphone() {
    command -v wpctl >/dev/null 2>&1 || { notify "MICROPHONE" "wpctl is not installed"; exit 0; }
    local muted
    muted="$(wpctl get-volume @DEFAULT_AUDIO_SOURCE@ | grep -c MUTED || true)"
    if (( muted > 0 )); then
        notify "MICROPHONE MUTED" "The thu'um is silent."
    else
        notify "MICROPHONE LIVE" "The thu'um carries."
    fi
}

brightness() {
    command -v brightnessctl >/dev/null 2>&1 || { notify "BRIGHTNESS" "brightnessctl is not installed"; exit 0; }
    local pct
    pct="$(brightnessctl -m | awk -F, '{gsub(/%/, "", $4); print $4}')"
    notify "BRIGHTNESS ${pct}%" "$(bar "$pct")"
}

case "${1:-}" in
    volume-up)
        wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+ 2>/dev/null || true
        volume
        ;;
    volume-down)
        wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- 2>/dev/null || true
        volume
        ;;
    volume-mute)
        wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle 2>/dev/null || true
        volume
        ;;
    mic-mute)
        wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle 2>/dev/null || true
        microphone
        ;;
    brightness-up)
        brightnessctl set 5%+ >/dev/null 2>&1 || true
        brightness
        ;;
    brightness-down)
        brightnessctl set 5%- >/dev/null 2>&1 || true
        brightness
        ;;
    *)
        echo "usage: $0 volume-up|volume-down|volume-mute|mic-mute|brightness-up|brightness-down" >&2
        exit 2
        ;;
esac
