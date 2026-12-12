#!/usr/bin/env bash
# Switch the installed rice between realistic and pixel without the repo.
set -euo pipefail

CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
STORE="$CONFIG/skyrim-rice"
ICONS="${XDG_DATA_HOME:-$HOME/.local/share}/icons"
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
# font.lua and tabbar.lua are machine-local WezTerm choices, not theme files.
wezterm_local="$(mktemp -d)"
trap 'rm -rf "$rofi_scripts" "$wezterm_local"' EXIT
if [ -d "$CONFIG/rofi/scripts" ]; then
    cp -a "$CONFIG/rofi/scripts/." "$rofi_scripts/"
fi
if [ -d "$CONFIG/wezterm" ]; then
    for f in font.lua tabbar.lua; do
        [ -f "$CONFIG/wezterm/$f" ] && cp -a "$CONFIG/wezterm/$f" "$wezterm_local/"
    done
fi

for dir in hypr rofi waybar swaync wezterm gtk-3.0 gtk-4.0 qt5ct qt6ct control-center connect-dialog; do
    rm -rf "$CONFIG/$dir"
    cp -a "$STORE/themes/$THEME/.config/$dir" "$CONFIG/$dir"
done

# GTK prefers GSettings over settings.ini when the schema is present; write
# the icon theme there too or an old GNOME value keeps winning.
if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark' 2>/dev/null || true
fi

# KDE apps do not read the qt6ct palette; keep their view colors per theme.
cp "$STORE/themes/$THEME/.config/kdeglobals" "$CONFIG/kdeglobals"

rm -rf "$CONFIG/mako"

rm -f "$CONFIG/starship.toml"
cp "$STORE/themes/$THEME/.config/starship.toml" "$CONFIG/starship.toml"
rm -rf "$CONFIG/fastfetch"
cp -a "$STORE/themes/$THEME/.config/fastfetch" "$CONFIG/fastfetch"

mkdir -p "$ICONS"
cp -a "$STORE/themes/"*/assets/cursors/. "$ICONS/"

mkdir -p "$CONFIG/rofi/scripts" "$CONFIG/waybar/scripts"
cp -a "$rofi_scripts/." "$CONFIG/rofi/scripts/"
mkdir -p "$CONFIG/wezterm"
cp "$STORE/wezterm/engine.lua" "$STORE/wezterm/tabbar_themes.lua" "$CONFIG/wezterm/"
for f in font.lua tabbar.lua; do
    if [ -f "$wezterm_local/$f" ]; then
        cp -a "$wezterm_local/$f" "$CONFIG/wezterm/"
    fi
done
# The XDG config is the only WezTerm config; drop the legacy symlink so it
# cannot shadow the palette, and bump the mtime so a running WezTerm reloads.
rm -f "$HOME/.wezterm.lua"
touch "$CONFIG/wezterm/wezterm.lua"
cp "$STORE/scripts/hold.py" "$STORE/scripts/skyrim-date.py" "$STORE/scripts/media.sh" \
    "$CONFIG/waybar/scripts/"
chmod +x "$CONFIG/rofi/scripts/keys.sh" "$CONFIG/rofi/scripts/shouts.sh" \
         "$CONFIG/rofi/scripts/windows.sh" \
         "$CONFIG/waybar/scripts/hold.py" "$CONFIG/waybar/scripts/skyrim-date.py" \
         "$CONFIG/waybar/scripts/media.sh" \
         "$STORE/scripts/wallpicker.py" "$STORE/scripts/wallpicker.sh" 2>/dev/null || true
rm -f "$CONFIG/rofi/scripts/wallpaper.sh"

# Waybar does not shell-expand tray icon paths.
sed -i "s|\$HOME/.config|$CONFIG|g" "$CONFIG/waybar/config.jsonc"
sed -i "s|\$HOME/.config|$CONFIG|g" "$CONFIG/qt5ct/qt5ct.conf" "$CONFIG/qt6ct/qt6ct.conf"

mkdir -p "$CONFIG/hypr/wallpapers"
rm -f "$CONFIG/hypr/wallpapers/"*.png "$CONFIG/hypr/wallpapers/"*.svg
cp "$STORE/themes/$THEME/assets/wallpapers/"*.png "$CONFIG/hypr/wallpapers/"
rm -f "$CONFIG/hypr/wordwall"*.png "$CONFIG/hypr/lock"*.png
cp "$STORE/themes/$THEME/assets/lock/"*.png "$CONFIG/hypr/"
cp "$STORE/holds.json" "$CONFIG/hypr/holds.json"
mkdir -p "$CONFIG/hypr/assets"
cp "$STORE/themes/$THEME/assets/chrome/grand-frame.png" "$CONFIG/hypr/assets/grand-frame.png"

printf '%s\n' "$THEME" > "$STORE/theme"
client_cursor="skyrim-$THEME"

echo "==> switched to $THEME"

if command -v hyprctl >/dev/null 2>&1 && hyprctl version >/dev/null 2>&1; then
    hyprctl reload >/dev/null 2>&1 || true

    hyprctl setcursor "$client_cursor" 24 >/dev/null 2>&1 || true

    pkill -x waybar 2>/dev/null || true
    setsid -f waybar >/dev/null 2>&1 || true

    pkill -x hyprpaper 2>/dev/null || true
    setsid -f hyprpaper >/dev/null 2>&1 || true

    pkill -x mako 2>/dev/null || true
    pkill -x swaync 2>/dev/null || true
    setsid -f swaync >/dev/null 2>&1 || true

 pkill -x nm-applet 2>/dev/null || true
 pkill -x blueman-applet 2>/dev/null || true
 systemctl --user mask blueman-applet.service 2>/dev/null || true

    sleep 0.5
    "$CONFIG/waybar/scripts/hold.py" --reapply >/dev/null 2>&1 || true
    command -v notify-send >/dev/null && notify-send "Skyrim rice" "$THEME theme" || true
else
    echo "Start or reload Hyprland to see the new theme."
fi
