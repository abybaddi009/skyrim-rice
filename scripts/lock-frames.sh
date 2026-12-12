#!/usr/bin/env bash
# hyprlock reload_cmd: advance the realistic lock by one video frame.
# Prints the path of a fixed JPEG that hyprlock reloads; the 1 s timer
# (background.reload_time) calls this again for the next frame.
set -euo pipefail

STORE="${XDG_CONFIG_HOME:-$HOME/.config}/skyrim-rice"
FRAMES="$STORE/lockframes"
RUNTIME="${XDG_RUNTIME_DIR:-/tmp}"
STATE="$RUNTIME/skyrim-lock-index"
OUT="$RUNTIME/skyrim-lock-frame.jpg"

shopt -s nullglob
frames=("$FRAMES"/*.jpg)
[ ${#frames[@]} -gt 0 ] || exit 0

index=0
[ -f "$STATE" ] && read -r index < "$STATE" || true
case "$index" in ''|*[!0-9]*) index=0 ;; esac
index=$(( index % ${#frames[@]} ))

cp -- "${frames[$index]}" "$OUT"
printf '%s' $(( (index + 1) % ${#frames[@]} )) > "$STATE"
printf '%s\n' "$OUT"
