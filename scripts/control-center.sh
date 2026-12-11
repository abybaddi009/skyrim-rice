#!/usr/bin/env bash
# Single-instance launcher for the GTK4 control-center pane. The pane is a
# normal floating toplevel, so Hyprland's imgborders gives it the stone frame.
set -euo pipefail

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
app="$config_home/skyrim-rice/scripts/control_center.py"
class="org.skyrim.ControlCenter"

focus_existing() {
    hyprctl dispatch "hl.dsp.focus({ window = \"class:$class\" })" >/dev/null 2>&1 || true
}

place_existing() {
    local mon_x mon_y mon_w scale x y
    read -r mon_x mon_y mon_w scale < <(
        hyprctl monitors -j 2>/dev/null |
            jq -r '.[0] | "\(.x) \(.y) \(.width) \(.scale)"'
    )
    [ -n "${mon_w:-}" ] || return 0
    x=$(awk -v mx="$mon_x" -v mw="$mon_w" -v s="$scale" \
        'BEGIN { printf "%d", mx + (mw / s) - 430 - 16 }')
    y=$(awk -v my="$mon_y" 'BEGIN { printf "%d", my + 40 }')
    hyprctl dispatch "hl.dsp.window.move({ window = \"class:$class\", x = $x, y = $y })" >/dev/null 2>&1 || true
    focus_existing
}

if hyprctl clients -j 2>/dev/null |
    jq -e --arg c "$class" '.[] | select(.class == $c)' >/dev/null 2>&1; then
    place_existing
    exit 0
fi

python3 "$app" &
pid=$!
for _ in $(seq 1 60); do
    if hyprctl clients -j 2>/dev/null |
        jq -e --arg c "$class" '.[] | select(.class == $c)' >/dev/null 2>&1; then
        place_existing
        break
    fi
    sleep 0.05
done
wait "$pid"
