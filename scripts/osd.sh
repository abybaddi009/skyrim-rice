#!/usr/bin/env bash
# Skyrim rice on-screen display: volume, microphone, brightness.
# Applies the wpctl/brightnessctl change, then sends the OSD update to the
# Quickshell skyrim IPC target. A missing/restarting shell is ignored so the
# media and brightness key bindings keep working.
# Usage: osd.sh volume-up|volume-down|volume-mute|mic-mute|brightness-up|brightness-down
set -euo pipefail

osd() {
    local kind="$1" value="$2"
    command -v qs >/dev/null 2>&1 || return 0
    qs ipc call skyrim showOsd "$kind" "$value" >/dev/null 2>&1 || true
}

sink_percent() {
    local vol="$1" pct
    pct="$(awk -v v="$vol" 'BEGIN { printf "%d", v * 100 }')"
    if (( pct < 0 )); then pct=0; fi
    if (( pct > 100 )); then pct=100; fi
    printf '%s' "$pct"
}

volume() {
    command -v wpctl >/dev/null 2>&1 || { echo "osd.sh: wpctl is not installed" >&2; exit 0; }
    local out muted vol pct
    out="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || true)"
    vol="$(awk '{print $2}' <<<"$out")"
    [[ -n "$vol" ]] || return 0
    muted=false
    grep -q 'MUTED' <<<"$out" && muted=true
    pct="$(sink_percent "$vol")"
    if [[ "$muted" == true ]]; then
        osd volume-muted "$pct"
    else
        osd volume "$pct"
    fi
}

microphone() {
    command -v wpctl >/dev/null 2>&1 || { echo "osd.sh: wpctl is not installed" >&2; exit 0; }
    local out muted vol pct
    out="$(wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null || true)"
    vol="$(awk '{print $2}' <<<"$out")"
    [[ -n "$vol" ]] || return 0
    muted=false
    grep -q 'MUTED' <<<"$out" && muted=true
    pct="$(sink_percent "$vol")"
    if [[ "$muted" == true ]]; then
        osd microphone-muted "$pct"
    else
        osd microphone "$pct"
    fi
}

brightness() {
    command -v brightnessctl >/dev/null 2>&1 || { echo "osd.sh: brightnessctl is not installed" >&2; exit 0; }
    local pct
    pct="$(brightnessctl -m 2>/dev/null | awk -F, '{gsub(/%/, "", $4); print $4}')"
    [[ -n "$pct" ]] || return 0
    osd brightness "$pct"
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
