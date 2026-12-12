#!/usr/bin/env bash
# Single-instance launcher for the GTK4 connection dialogs. The window is an
# undecorated floating toplevel, centered; imgborders draws the stone frame.
set -uo pipefail
mode="${1:-}"
case "$mode" in
wifi) class="org.skyrim.WifiDialog" ;;
bluetooth) class="org.skyrim.BluetoothDialog" ;;
*) printf 'usage: connect-dialog.sh wifi|bluetooth\n' >&2; exit 2 ;;
esac
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
store="$config_home/skyrim-rice"
app="$store/scripts/connect_dialog.py"
[ -f "$app" ] || { notify-send "The Hold" "connect_dialog.py is missing" 2>/dev/null || true; exit 1; }
has() { command -v "$1" >/dev/null 2>&1; }
if has hyprctl && has jq; then
if hyprctl clients -j 2>/dev/null |
jq -e --arg class "$class" '.[] | select(.class == $class)' >/dev/null 2>&1; then
hyprctl dispatch "hl.dsp.focus({ window = \"class:$class\" })" >/dev/null 2>&1 || true
exit 0
fi
fi
python3 "$app" "$mode" &
pid=$!
if has hyprctl && has jq; then
for _ in $(seq 1 60); do
if hyprctl clients -j 2>/dev/null |
jq -e --arg class "$class" '.[] | select(.class == $class)' >/dev/null 2>&1; then
read -r mon_x mon_y mon_w mon_h scale < <(hyprctl monitors -j 2>/dev/null |
jq -r '.[0] | "\(.x) \(.y) \(.width) \(.height) \(.scale)"')
if [ -n "${scale:-}" ]; then
x=$(awk -v mx="$mon_x" -v mw="$mon_w" -v s="$scale" \
'BEGIN { printf "%d", mx + (mw / s - 470) / 2 }')
y=$(awk -v my="$mon_y" -v mh="$mon_h" -v s="$scale" \
'BEGIN { printf "%d", my + (mh / s - 560) / 2 }')
hyprctl dispatch "hl.dsp.window.move({ window = \"class:$class\", x = $x, y = $y })" >/dev/null 2>&1 || true
fi
hyprctl dispatch "hl.dsp.focus({ window = \"class:$class\" })" >/dev/null 2>&1 || true
break
fi
sleep 0.05
done
fi
wait "$pid"
