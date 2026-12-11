#!/usr/bin/env bash
# Launch the themed terminal, falling back to the first terminal that works.
# Optional arguments are the command to run inside the terminal.
set -uo pipefail

log="${XDG_STATE_HOME:-$HOME/.local/state}/skyrim-rice/terminal.log"
mkdir -p "$(dirname "$log")"

[ "${1:-}" = "--" ] && shift

if [ "$#" -gt 0 ] && ! command -v "$1" >/dev/null 2>&1; then
    notify-send "Skyrim rice" "Command not found: $1" 2>/dev/null || true
    exit 127
fi

# WezTerm needs `--` before the command; the others take it directly.
if command -v wezterm >/dev/null 2>&1; then
    if [ "$#" -gt 0 ]; then
        wezterm start --always-new-process -- "$@" >>"$log" 2>&1
    else
        wezterm start --always-new-process >>"$log" 2>&1
    fi
    rc=$?
    [ "$rc" -eq 0 ] && exit 0
    printf '%s wezterm failed (%d)\n' "$(date -Is)" "$rc" >>"$log"
fi

for term in foot kitty alacritty xterm; do
    command -v "$term" >/dev/null 2>&1 || continue
    if { [ "$term" = xterm ] || [ "$term" = alacritty ]; } && [ "$#" -gt 0 ]; then
        "$term" -e "$@" >>"$log" 2>&1
    else
        "$term" "$@" >>"$log" 2>&1
    fi
    rc=$?
    [ "$rc" -eq 0 ] && exit 0
    printf '%s %s failed (%d)\n' "$(date -Is)" "$term" "$rc" >>"$log"
done

notify-send "Skyrim rice" "No terminal could be launched; see $log" 2>/dev/null || true
exit 1
