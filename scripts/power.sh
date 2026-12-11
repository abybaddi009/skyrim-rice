#!/usr/bin/env bash
# SKYRIM RICE power menu: themed rofi list plus live battery state.
set -euo pipefail

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
rofi_theme="$config_home/rofi/power.rasi"

bat_dir=""
for d in /sys/class/power_supply/BAT*; do
    if [ -r "$d/capacity" ]; then
        bat_dir="$d"
        break
    fi
done
if [ -n "$bat_dir" ]; then
    capacity="$(cat "$bat_dir/capacity" 2>/dev/null || printf '?')"
    status="$(cat "$bat_dir/status" 2>/dev/null || printf 'Unknown')"
    info="${capacity}% · ${status}"
else
    info="Battery unknown"
fi

choice="$(printf '%s\n' "Lock" "Log out" "Suspend" "Hibernate" "Reboot" "Shut down" \
    | "$config_home/skyrim-rice/scripts/rofi-x11.sh" -dmenu -i -p "POWER" -mesg "$info" -theme "$rofi_theme")" || exit 0
[ -n "$choice" ] || exit 0

case "$choice" in
    Lock) exec hyprlock ;;
    "Log out") exec hyprctl dispatch exit ;;
    Suspend) exec systemctl suspend ;;
    Hibernate) exec systemctl hibernate ;;
    Reboot) exec systemctl reboot ;;
    "Shut down") exec systemctl poweroff ;;
esac
