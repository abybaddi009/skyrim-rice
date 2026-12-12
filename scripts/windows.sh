#!/usr/bin/env bash
# Rofi script mode: Hyprland's window list.
#
# Rofi's built-in `window` mode enumerates X11 clients through libwnck, so
# native Wayland toplevels never show up there. Hyprland knows every window;
# list its clients instead and focus the chosen address.
set -u

# Selection: rofi re-runs the script with the row text as $1 and the row's
# info field as ROFI_INFO.
if [ "${ROFI_RETV:-0}" -ne 0 ]; then
    [ -n "${ROFI_INFO:-}" ] || exit 0
    hyprctl dispatch "hl.dsp.focus({ window = \"address:$ROFI_INFO\" })" >/dev/null 2>&1 || true
    exit 0
fi

clients="$(hyprctl -j clients 2>/dev/null)" || {
    printf 'NO LIVE HYPRLAND SESSION\n'
    exit 0
}

printf '%s' "$clients" | jq -r '
    .[]
    | select(.mapped and .class != "Rofi")
    | "\(if (.title // "") == "" then .class else .title end) · \(.class)\u0000info\u001f\(.address)"
'
