#!/usr/bin/env bash
# Run rofi as a managed XWayland toplevel so Hyprland's imgborders draws the
# same stone window frame around it as every other window. A native Wayland
# rofi is a layer surface, and a plain X11 rofi is an override-redirect popup;
# both are skipped by the compositor's decoration system. -normal-window makes
# it a regular managed toplevel instead.
set -euo pipefail
export DISPLAY="${DISPLAY:-:1}"
unset WAYLAND_DISPLAY
exec rofi -normal-window "$@"
