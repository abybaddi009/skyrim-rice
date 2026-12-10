#!/usr/bin/env bash
# Rofi script mode: list the shouts; execute on selection.
set -u

case "${1:-}" in
    LOCK)    exec hyprlock ;;
    SUSPEND) exec systemctl suspend ;;
    LOGOUT)  exec hyprctl dispatch exit ;;
    REBOOT)  exec systemctl reboot ;;
esac

printf 'LOCK\0icon\x1fsystem-lock-screen\n'
printf 'SUSPEND\0icon\x1fsystem-suspend\n'
printf 'LOGOUT\0icon\x1fsystem-log-out\n'
printf 'REBOOT\0icon\x1fsystem-reboot\n'
