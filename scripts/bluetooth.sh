#!/usr/bin/env bash
# Bluetooth device selector. blueman's manager needs its applet and does not
# take the compositor frame, so the bar opens this rofi menu in the same
# managed XWayland frame as the rest of the session.
set -euo pipefail

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
rofi_theme="$config_home/rofi/frame.rasi"
rofi_bin="$config_home/skyrim-rice/scripts/rofi-x11.sh"

notify() { notify-send "Skyrim rice" "$1" >/dev/null 2>&1 || true; }

devices() {
    bluetoothctl devices 2>/dev/null |
        sed -nE 's/^Device ([0-9A-Fa-f:]+) (.*)$/\2\t\1/p'
}

is_connected() {
    bluetoothctl info "$1" 2>/dev/null | grep -q 'Connected: yes'
}

choose() {
    local rows="$1" choice mac
    choice="$("$rofi_bin" -dmenu -i -p "BLUETOOTH" -theme "$rofi_theme" \
        -mesg "Select a device to connect or disconnect, or SCAN" <<<"$rows")" || exit 0
    case "$choice" in
        '') exit 0 ;;
        SCAN)
            notify "Scanning for devices..."
            bluetoothctl --timeout 8 scan on >/dev/null 2>&1 || true
            choose "$(printf 'SCAN\n%s' "$(devices)")"
            ;;
        *)
            mac="${choice##*$'\t'}"
            if is_connected "$mac"; then
                bluetoothctl disconnect "$mac" >/dev/null 2>&1 || true
                notify "Disconnected ${choice%%$'\t'*}"
            else
                bluetoothctl connect "$mac" >/dev/null 2>&1 || true
                notify "Connected ${choice%%$'\t'*}"
            fi
            ;;
    esac
}

powered="$(bluetoothctl show 2>/dev/null | awk '/Powered:/ {print $2; exit}')"
if [ -z "$powered" ]; then
    notify "No Bluetooth controller"
    exit 0
fi
if [ "$powered" != "yes" ]; then
    choice="$("$rofi_bin" -dmenu -i -p "BLUETOOTH" -theme "$rofi_theme" \
        -mesg "Bluetooth is off" <<<"TURN ON BLUETOOTH")" || exit 0
    [ "$choice" = "TURN ON BLUETOOTH" ] || exit 0
    bluetoothctl power on >/dev/null 2>&1 || true
    notify "Bluetooth on"
fi

choose "$(printf 'SCAN\n%s' "$(devices)")"
