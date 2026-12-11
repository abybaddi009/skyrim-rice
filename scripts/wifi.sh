#!/usr/bin/env bash
# Wi-Fi network picker. Rofi runs as a managed XWayland toplevel so imgborders
# gives it the same stone frame as other windows. Select a network to connect,
# or the active network to disconnect.
set -euo pipefail

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
skyrim="$config_home/skyrim-rice"
rofi_bin="$skyrim/scripts/rofi-x11.sh"
rofi_theme="$config_home/rofi/frame.rasi"

notify() { notify-send "Skyrim rice" "$1" >/dev/null 2>&1 || true; }

[ -x "$rofi_bin" ] || { notify "rofi-x11.sh is missing"; exit 0; }
[ -f "$rofi_theme" ] || rofi_theme="$config_home/rofi/config.rasi"

wifi_dev="$(nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null |
    awk -F: '$2 == "wifi" && $1 !~ /^p2p-/ { print $1; exit }')"
if [ -z "$wifi_dev" ]; then
    notify "No Wi-Fi device"
    exit 0
fi

rows=""
while IFS=: read -r in_use ssid signal security; do
    [ -n "$ssid" ] || continue
    ssid="${ssid//\\:/:}"
    marker=' '
    [ "$in_use" = "*" ] && marker='*'
    printf -v row '%s\t%s\t%s%%\t%s' "$marker" "$ssid" "$signal" "$security"
    rows+="$row"$'\n'
done < <(nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan yes 2>/dev/null)

if [ -z "$rows" ]; then
    notify "No Wi-Fi networks found"
    exit 0
fi

choice="$("$rofi_bin" -dmenu -i -p "WI-FI" -theme "$rofi_theme" \
    -mesg "Select a network to connect, or the active one to disconnect" \
    <<<"${rows%$'\n'}")" || exit 0
[ -n "$choice" ] || exit 0

marker="$(cut -f1 <<<"$choice")"
ssid="$(cut -f2 <<<"$choice")"
security="$(cut -f4 <<<"$choice")"

if [ "$marker" = "*" ]; then
    if nmcli connection down id "$ssid" >/dev/null 2>&1; then
        notify "Disconnected $ssid"
    else
        notify "Could not disconnect $ssid"
    fi
    exit 0
fi

if [ -n "$security" ] && [ "$security" != "--" ]; then
    password="$("$rofi_bin" -dmenu -password -p "PASSWORD · $ssid" \
        -theme "$rofi_theme")" || exit 0
    [ -n "$password" ] || exit 0
    if nmcli device wifi connect "$ssid" password "$password" >/dev/null 2>&1; then
        notify "Connected $ssid"
    else
        notify "Could not connect to $ssid"
    fi
else
    if nmcli device wifi connect "$ssid" >/dev/null 2>&1; then
        notify "Connected $ssid"
    else
        notify "Could not connect to $ssid"
    fi
fi
