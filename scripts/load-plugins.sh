#!/usr/bin/env bash
# Hyprland evaluates hyprland.lua before hyprpm has loaded plugins. The
# imgborders block is guarded by is_plugin_loaded, so load the plugins first and
# then re-evaluate the config. Run once from hyprland.start.
set -euo pipefail
hyprpm reload
hyprctl reload
