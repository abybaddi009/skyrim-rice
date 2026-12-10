#!/usr/bin/env bash
# Switch the installed rice between realistic and pixel without the repo.
set -euo pipefail

CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
STORE="$CONFIG/skyrim-rice"
CURRENT="$(cat "$STORE/theme" 2>/dev/null || echo realistic)"

case "${1:-next}" in
    next|"")
        if [[ "$CURRENT" == "pixel" ]]; then THEME=realistic; else THEME=pixel; fi
        ;;
    realistic|pixel) THEME="$1" ;;
    *)
        echo "usage: $0 [realistic|pixel|next]" >&2
        exit 2
        ;;
esac

if [[ ! -d "$STORE/themes/$THEME" ]]; then
    echo "theme store missing: $STORE/themes/$THEME" >&2
    exit 1
fi

# Rofi scripts are shared by both themes and must survive the directory swap.
rofi_scripts="$(mktemp -d)"
trap 'rm -rf "$rofi_scripts"' EXIT
if [ -d "$CONFIG/rofi/scripts" ]; then
    cp -a "$CONFIG/rofi/scripts/." "$rofi_scripts/"
fi

for dir in hypr rofi waybar mako wezterm; do
    rm -rf "$CONFIG/$dir"
    cp -a "$STORE/themes/$THEME/.config/$dir" "$CONFIG/$dir"
done

mkdir -p "$CONFIG/rofi/scripts"
cp -a "$rofi_scripts/." "$CONFIG/rofi/scripts/"
if [ -d "$STORE/scripts" ]; then
    cp -a "$STORE/scripts/." "$CONFIG/rofi/scripts/"
fi
chmod +x "$CONFIG/rofi/scripts/keys.sh" "$CONFIG/rofi/scripts/shouts.sh" 2>/dev/null || true

# Waybar does not shell-expand tray icon paths.
sed -i "s|\$HOME|$HOME|g" "$CONFIG/waybar/config.jsonc"

mkdir -p "$CONFIG/hypr/wallpapers"
rm -f "$CONFIG/hypr/wallpapers/"*.png "$CONFIG/hypr/wallpapers/"*.svg
cp "$STORE/themes/$THEME/assets/wallpapers/"*.png "$CONFIG/hypr/wallpapers/"
rm -f "$CONFIG/hypr/wordwall"*.png "$CONFIG/hypr/lock"*.png
cp "$STORE/themes/$THEME/assets/lock/"*.png "$CONFIG/hypr/"
if [ -f "$CONFIG/hypr/lock-tundra.png" ]; then
  ln -sf lock-tundra.png "$CONFIG/hypr/lock.png"
fi
printf '%s\n' "$THEME" > "$STORE/theme"

echo "==> switched to $THEME"

if command -v hyprctl >/dev/null 2>&1 && hyprctl version >/dev/null 2>&1; then
    hyprctl reload >/dev/null 2>&1 || true

    pkill -x waybar 2>/dev/null || true
    setsid -f waybar >/dev/null 2>&1 || true

    pkill -x hyprpaper 2>/dev/null || true
    setsid -f hyprpaper >/dev/null 2>&1 || true

    pkill -x mako 2>/dev/null || true
    setsid -f mako >/dev/null 2>&1 || true

    sleep 0.5
    "$CONFIG/waybar/scripts/hold.py" --reapply >/dev/null 2>&1 || true
    command -v notify-send >/dev/null && notify-send "Skyrim rice" "$THEME theme" || true
else
    echo "Start or reload Hyprland to see the new theme."
fi
