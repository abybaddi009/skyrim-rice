#!/usr/bin/env bash
# SKYRIM RICE installer - copies one of the two dotfile themes into $HOME.
# Nothing is installed system-wide.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
FONTS="${XDG_DATA_HOME:-$HOME/.local/share}/fonts"
ICONS="${XDG_DATA_HOME:-$HOME/.local/share}/icons"
STORE="$CONFIG/skyrim-rice"

case "${1:-realistic}" in
    --theme) THEME="${2:-}" ;;
    realistic|pixel) THEME="${1:-realistic}" ;;
    *) THEME="${1:-}" ;;
esac
if [[ "$THEME" != "realistic" && "$THEME" != "pixel" ]]; then
    echo "usage: $0 [realistic|pixel]" >&2
    exit 2
fi

say() { printf '\033[1;38;5;179m==>\033[0m %s\n' "$*"; }

say "Installing the $THEME theme into $CONFIG"
mkdir -p "$CONFIG" "$FONTS"

# Keep both variants installed so switch-theme.sh works without the repo.
mkdir -p "$STORE/themes"
cp -a "$ROOT/themes/." "$STORE/themes/"

for dir in hypr rofi waybar swaync wezterm gtk-3.0 gtk-4.0 qt5ct qt6ct control-center; do
    rm -rf "$CONFIG/$dir"
    cp -a "$ROOT/themes/$THEME/.config/$dir" "$CONFIG/$dir"
done

# mako was replaced by swaync; drop its obsolete config.
rm -rf "$CONFIG/mako"

# Waybar does not shell-expand tray icon paths.
sed -i "s|\$HOME/.config|$CONFIG|g" "$CONFIG/waybar/config.jsonc"
sed -i "s|\$HOME/.config|$CONFIG|g" "$CONFIG/qt5ct/qt5ct.conf" "$CONFIG/qt6ct/qt6ct.conf"

# Shell files live beside the config directories, not inside one.
rm -f "$CONFIG/starship.toml"
cp "$ROOT/themes/$THEME/.config/starship.toml" "$CONFIG/starship.toml"
rm -rf "$CONFIG/fastfetch"
cp -a "$ROOT/themes/$THEME/.config/fastfetch" "$CONFIG/fastfetch"

say "Installing both cursor themes"
mkdir -p "$ICONS"
cp -a "$ROOT/themes/"*/assets/cursors/. "$ICONS/"
cp "$ROOT/assets/cursors/LICENSE" "$STORE/LICENSE-cursors"

say "Installing generated art and the hold map"
mkdir -p "$CONFIG/hypr/wallpapers"
rm -f "$CONFIG/hypr/wallpapers/"*.png "$CONFIG/hypr/wallpapers/"*.svg
cp "$ROOT/themes/$THEME/assets/wallpapers/"*.png "$CONFIG/hypr/wallpapers/"
rm -f "$CONFIG/hypr/wordwall"*.png "$CONFIG/hypr/lock"*.png
cp "$ROOT/themes/$THEME/assets/lock/"*.png "$CONFIG/hypr/"
if [ -f "$CONFIG/hypr/lock-tundra.png" ]; then
  ln -sf lock-tundra.png "$CONFIG/hypr/lock.png"
fi
cp "$ROOT/assets/holds.json" "$CONFIG/hypr/holds.json"
cp "$ROOT/assets/holds.json" "$STORE/holds.json"
mkdir -p "$CONFIG/hypr/assets"
cp "$ROOT/themes/$THEME/assets/chrome/grand-frame.png" "$CONFIG/hypr/assets/grand-frame.png"

say "Installing shared helpers and the theme switcher"
mkdir -p "$CONFIG/waybar/scripts" "$CONFIG/rofi/scripts" "$STORE/scripts"
cp "$ROOT/scripts/shouts.sh" "$ROOT/scripts/keys.sh" \
   "$ROOT/scripts/osd.sh" "$ROOT/scripts/clipboard.sh" \
   "$ROOT/scripts/terminal.sh" "$ROOT/scripts/power.sh" "$ROOT/scripts/bluetooth.sh" \
   "$ROOT/scripts/wifi.sh" "$ROOT/scripts/control_center.py" "$ROOT/scripts/control-center.sh" \
   "$ROOT/scripts/calendar.py" "$ROOT/scripts/load-plugins.sh" \
   "$STORE/scripts/"
cp "$ROOT/scripts/hold.py" "$ROOT/scripts/skyrim-date.py" "$ROOT/scripts/media.sh" \
    "$STORE/scripts/"
cp "$ROOT/scripts/hold.py" "$ROOT/scripts/skyrim-date.py" "$ROOT/scripts/media.sh" \
    "$CONFIG/waybar/scripts/"
cp "$ROOT/scripts/shouts.sh" "$CONFIG/rofi/scripts/"
cp "$ROOT/scripts/keys.sh" "$CONFIG/rofi/scripts/"
cp "$ROOT/scripts/rofi-x11.sh" "$CONFIG/rofi/scripts/"
cp "$ROOT/switch-theme.sh" "$STORE/switch-theme.sh"
chmod +x "$CONFIG/waybar/scripts/hold.py" \
         "$CONFIG/waybar/scripts/skyrim-date.py" \
         "$CONFIG/waybar/scripts/media.sh" \
         "$CONFIG/rofi/scripts/shouts.sh" \
         "$CONFIG/rofi/scripts/keys.sh" \
         "$CONFIG/rofi/scripts/rofi-x11.sh" \
         "$STORE/scripts/osd.sh" \
         "$STORE/scripts/clipboard.sh" \
         "$STORE/scripts/terminal.sh" \
    "$STORE/scripts/power.sh" \
    "$STORE/scripts/bluetooth.sh" \
    "$STORE/scripts/wifi.sh" \
    "$STORE/scripts/control_center.py" \
    "$STORE/scripts/control-center.sh" \
    "$STORE/scripts/calendar.py" \
    "$STORE/scripts/load-plugins.sh" \
         "$STORE/scripts/hold.py" \
         "$STORE/scripts/skyrim-date.py" \
         "$STORE/scripts/media.sh" \
         "$STORE/switch-theme.sh"
printf '%s\n' "$THEME" > "$STORE/theme"

say "Installing fonts (Silkscreen, Cinzel, Oswald, JetBrains Mono)"
if compgen -G "$ROOT/assets/fonts/*.ttf" >/dev/null; then
    cp "$ROOT/assets/fonts/"*.ttf "$FONTS/"
    command -v fc-cache >/dev/null && fc-cache -f "$FONTS" >/dev/null
fi

say "Checking session binaries"
missing=()
for bin in hyprland hyprpm waybar hyprpaper hypridle rofi wezterm nm-applet blueman-applet pavucontrol cliphist swaync iw jq; do
    command -v "$bin" >/dev/null 2>&1 || missing+=("$bin")
done
if [ ${#missing[@]} -gt 0 ]; then
    printf '  missing: %s\n' "${missing[*]}"
    cat <<'EOF'
  install with:
    sudo pacman -S --needed hyprland hyprpm waybar hyprpaper hyprlock hypridle rofi \
      wezterm grim slurp wl-clipboard cliphist swaync libnotify brightnessctl \
      playerctl network-manager-applet blueman pavucontrol iw \
  python python-gobject gtk4 jq
EOF
fi

cat <<EOF

Done: $THEME. Required packages (Arch):
  hyprland hyprpm waybar hyprpaper hyprlock hypridle rofi wezterm grim slurp
  wl-clipboard cliphist swaync libnotify brightnessctl playerctl wireplumber pipewire
  network-manager-applet blueman pavucontrol
  qt5ct qt6ct papirus-icon-theme noto-fonts python
  starship fastfetch
  Window-frame plugin: hyprpm update; hyprpm add https://codeberg.org/zacoons/imgborders; hyprpm enable imgborders
  Optional terminal fallback: foot (the launcher tries it after WezTerm)

Switch live between the installed themes with:
  ~/.config/skyrim-rice/switch-theme.sh next
  ~/.config/skyrim-rice/switch-theme.sh realistic
  ~/.config/skyrim-rice/switch-theme.sh pixel

Controls: SUPER+Return terminal · SUPER+R applications ·
SUPER+Tab window switcher · SUPER+Shift+R shouts · SUPER+Shift+K keybindings ·
SUPER+Shift+T toggle theme · SUPER+Shift+V clipboard history ·
SUPER+L lock · SUPER+Q close · SUPER+F fullscreen · SUPER+V float ·
SUPER+1..8 holds · SUPER+Shift+1..8 move window · SUPER+S scratchpad ·
PRINT region screenshot · Shift+Print full screenshot ·
SUPER+Print save screenshot.

The eight holds own workspaces 1..8 and their scenes. Regenerate the pixel
theme with: python3 scripts/make_pixel_art.py --all
Regenerate the realistic theme from generated/ with:
  python3 scripts/import_generated.py

Config lives in ~/.config/hypr/hyprland.lua (Hyprland >= 0.57 Lua API).
GTK/Qt apps that are already running may need a restart after a theme switch;
the greeter/display manager is outside the session and is not themed.
EOF
