# Skyrim rice - Hyprland

Two Skyrim-flavoured Hyprland rices from one repo:

- **realistic** - charcoal, cold steel, parchment and ember; Cinzel/Oswald
  display type, generated hold landscapes, a carved-stone wallpaper atlas,
a live video-frame lock.
- **pixel** - a 320x200 16-colour RPG at 8x; Silkscreen type, pixel holds,
  a compass bar, and a framed tray with pixel icons.

Both ship GTK 3/4 and Qt 5/6 chrome, Papirus-Dark icons, themed cursors,
Starship/Fastfetch colours, a swaync OSD, clipboard history, a control center, a calendar, and
screenshots. Hyprland 0.57 Lua config; Wayland only. Details:
[SPEC.md](SPEC.md).

## Screenshots

Live 1920x1080 captures.

**realistic**

![realistic desktop](out/realistic-desktop.png)
![realistic launcher](out/realistic-launcher.png)
![realistic control center](out/realistic-control-center.png)
![realistic calendar](out/realistic-calendar.png)
![realistic wallpaper atlas](out/atlas-realistic.png)

**pixel**

![pixel desktop](out/pixel-desktop.png)
![pixel launcher](out/pixel-launcher.png)
![pixel wallpaper atlas](out/atlas-pixel.png)

## Install

```sh
./install.sh realistic    # default
./install.sh pixel
```

The installer copies one theme into `~/.config`, stores **both** themes under
`~/.config/skyrim-rice/themes`, installs the bundled fonts and cursor themes,
and writes the active theme to `~/.config/skyrim-rice/theme`. Existing
`hypr`, `rofi`, `waybar`, `swaync`, `wezterm`, `gtk-3.0`, `gtk-4.0`,
`qt5ct`, `qt6ct`, `kdeglobals`, `starship.toml`, and `fastfetch` are replaced;
back them up first.

Switch later without the repo:

```sh
~/.config/skyrim-rice/switch-theme.sh next
~/.config/skyrim-rice/switch-theme.sh realistic
~/.config/skyrim-rice/switch-theme.sh pixel
```

`SUPER + Shift + T` does the same.

Packages (Arch):

```sh
sudo pacman -S --needed hyprland hyprpm waybar hyprpaper hyprlock hypridle rofi \
  wezterm dolphin ffmpeg grim slurp wl-clipboard cliphist swaync libnotify jq iw \
  playerctl wireplumber pipewire brightnessctl \
  network-manager-applet blueman pavucontrol \
  qt5ct qt6ct papirus-icon-theme noto-fonts \
  python python-gobject gtk4 starship fastfetch
```

`mako` is retired: `sudo pacman -R mako` if it is still installed.

The stone frame comes from the `imgborders` plugin:

```sh
hyprpm update
hyprpm add https://codeberg.org/zacoons/imgborders
hyprpm enable imgborders
```

`scripts/load-plugins.sh` runs `hyprpm reload` and then `hyprctl reload` at
session start, so the guarded frame block applies after the plugin loads.
Fonts are bundled, so the Nerd Font package is optional.

## Terminal

WezTerm ships with the rice palette (`Skyrim` and `Skyrim Pixel`, one per
theme); the type and the tab bar are chosen per machine at install time. Both
palettes share `assets/wezterm/engine.lua`, installed next to the config.

```sh
./install.sh --font-pick              # choose the terminal family
./install.sh --font 'Victor Mono Nerd Font'
./install.sh --tabbar-list            # previews for every separator and style
./install.sh --tabbar-pick            # choose both interactively
./install.sh --tabbar-separator rule --tabbar-style flat
```

The first interactive install asks for both when no choice is saved yet. The
choice lives in `$XDG_CONFIG_HOME/wezterm/font.lua` and `tabbar.lua`, never in
the repo, and `switch-theme.sh` carries it across a theme swap.

Separators: `powerline`, `rounded`, `slant`, `backslant`, `flames`, `pixel`,
`wave`, `rule`, `none`. Styles: `subtle`, `strong`, `flat`, `underline`.
Without a saved choice WezTerm uses the `rule` separator and the `flat` style.
`fzf` makes the font picker searchable; without it the installer lists the
monospace families.

## Bar and control center

The bar carries the hold/compass, the Tamrielic date (click it for the
calendar), the clock, media, the tray, and a cog. The cog opens the control
center: volume, battery, Wi-Fi with SSID and signal, Bluetooth, brightness,
and microphone. Wi-Fi and Bluetooth each carry a bronze switch that toggles
the radio (`nmcli radio wifi`, `bluetoothctl power`); the chevrons open GTK4
Wi-Fi and Bluetooth panes with a scan button, live signal, and an inline
password field. There are no separate volume, battery, or
Bluetooth modules on the bar.

Tray icons use generated bronze line art (realistic) or 16x16 pixel icons
(pixel); unknown SNI icons keep their own art. NetworkManager and Blueman
applets are retired.

## Chrome

GTK/Qt apps get the active palette and type through per-theme configs; new
windows pick up a live switch, running toolkits keep their old colours until
restarted. Every native toplevel, the control center, and the calendar use
the generated 9-slice stone frame drawn by `imgborders` from
`themes/*/assets/chrome/grand-frame.png`. `border_size` is 0 and both border
colours are transparent. The bar has a 1px stone rule, the launcher is its
journal plate, and swaync notifications use the frame lip (steel for low,
stone for normal, ember for critical). Bronze stays a text and selection
accent, never a panel border.

Rofi runs through `scripts/rofi-x11.sh` as a managed XWayland toplevel so the
same plugin decorates it. Without the plugin the built-in 2px border is the
fallback.

## Holds and the lock

Workspaces 1-8 map to Whiterun/tundra, Morthal/marsh, Falkreath/pine,
Solitude/coast, Windhelm/volcanic, Riften/autumn, Markarth/stone, and
Winterhold/glacier. `hold.py` swaps the wallpaper. `SUPER+Shift+W` opens
**The Atlas of Holds**: a floating carved-stone picker window with the
compositor's existing grand border; inside, a rail of the
eight scenes, a live hero preview, a compass, and a fit cycle. Choose with the
arrows or `1`-`8`, press `Enter` (or the gold plate) to assign that hold to
the current workspace. The atlas writes the hold map and runtime hold state,
so switching away and back re-applies the chosen scene; the bar, compass and
lock follow. `B` or the `BROWSE` plate opens a file chooser for your own PNG,
JPEG or WebP; the image is copied under
`~/.config/skyrim-rice/wallpapers/custom/` and recorded per workspace in
`~/.config/skyrim-rice/wallpaper-overrides.json`. `hold.py` applies that
override on workspace changes and theme switches, so it persists like a hold;
selecting any of the eight holds clears it. The rail stays the eight holds.
Press `Esc` to close without assigning. The realistic lock cycles
1 fps frames from `assets/Skyrim Final Hd Live Wallpaper_1080p.mp4` (hyprlock
`reload_cmd`, cross-faded); the pixel lock is a transparent word wall over
the live desktop. If the lock screen stalls (for example after a VT switch),
`SUPER` + `Shift` + `L` restarts it with a clean input state. Hyprland's
`misc:allow_session_lock_restore` is enabled so a killed locker cannot leave
the session permanently locked.

## Controls

| Keys | Action |
|---|---|
| `SUPER` + `Return` | terminal |
| `SUPER` + `E` | file manager (Dolphin) |
| `SUPER` + `R` | rofi applications |
| `SUPER` + `Tab` | rofi window switcher |
| `SUPER` + `Shift` + `W` | wallpaper atlas (hold rail, preview, fit, assign, own image) |
| `SUPER` + `Shift` + `R` | rofi shouts (lock, suspend, logout, reboot) |
| `SUPER` + `Shift` + `K` | keybindings page (also the bar's `?`) |
| `SUPER` + `Shift` + `T` | switch realistic <-> pixel |
| `SUPER` + `Shift` + `V` | clipboard history in rofi |
| `SUPER` + `L` | lock screen |
| `SUPER` + `Shift` + `L` | restart the lock screen (recovery while locked) |
| `SUPER` + `Q` / `M` | close window / exit Hyprland |
| `SUPER` + `F` | fullscreen |
| `SUPER` + `V` | toggle float |
| `SUPER` + `1..8` | switch hold |
| `SUPER` + `Shift` + `1..8` | move window to hold |
| `SUPER` + `S` / `Shift` + `S` | scratchpad / send to scratchpad |
| `SUPER` + arrows | focus; add `Shift` to move |
| `Print` | region screenshot -> clipboard |
| `Shift` + `Print` | full screenshot -> clipboard |
| `SUPER` + `Print` | save screenshot to `~/Pictures/Screenshots` |

## What's in here

| Path | What |
|---|---|
| `themes/realistic/` | Cinzel/Oswald theme: Hyprland, bar, rofi, swaync, WezTerm, lock, connection pane, wallpaper |
| `themes/pixel/` | Silkscreen/16-colour theme for the same surfaces |
| `themes/*/.config/gtk-*`, `qt*ct` | GTK 3/4 and Qt 5/6 chrome |
| `themes/*/assets/` | wallpapers, lock art, transparent UI art, icons, cursors, stone frames |
| `scripts/` | the Atlas of Holds wallpaper picker, control center, calendar, OSD, Wi-Fi/Bluetooth, clipboard, theme helpers, art generators |
| `assets/` | fonts, cursor art, holds map |
| `install.sh`, `switch-theme.sh` | deployment and live theme switch |
| `test/run-container.sh` | nested Hyprland smoke test |
| `SPEC.md`, `PROMPTS.md` | design intent and external art prompts |
| `out/` | screenshots used by this README |

## Nested test

No host packages, 1280x720 nested Hyprland in a rootless Arch container:

```sh
./test/run-container.sh
SKYRIM_MOD=ALT ./test/run-container.sh    # if KDE steals SUPER
```

The nested bindings use `ALT` in that example: `ALT+Return`, `ALT+R`,
`ALT+L`, `ALT+M`.

## Art

- Realistic wallpapers (and the retained per-hold lock composites) are
  imported by `python3 scripts/import_generated.py`; the realistic lock
  frames are extracted from the bundled live wallpaper. Procedural
  generators remain reproducible fallbacks.
- Pixel art: `python3 scripts/make_pixel_art.py --all` (320x200 at 8x,
  16 colours, no game assets). Tray icons:
  `python3 scripts/make_pixel_icons.py`.
- Cursors: `python3 scripts/make_cursors.py`; source attribution is in
  `assets/cursors/LICENSE`.
- UI icons, filigree, hold sigils, constellations, weather and moon phases:
  `python3 scripts/make_ui_art.py` (both themes, transparent PNGs plus
  `manifest.json`; `--family`, `--only`, `--verify`, model sources cached in
  `generated/ui/`). The connection panes and calendar read the installed
  copies from `themes/<theme>/assets/ui/`.
- Lock frames: `scripts/make_lock_frames.sh` extracts the 1 fps frames from
  `assets/Skyrim Final Hd Live Wallpaper_1080p.mp4` for the realistic lock.
  The per-hold lock composites from `python3 scripts/make_lock_art.py`
  remain in the repo but the realistic lock no longer links them.
- Launcher plates and external generation prompts: [PROMPTS.md](PROMPTS.md).
- Do not run a procedural generator over imported generated art unless you
  intend to replace it.

## Palette

Realistic: `#0a1218` night · `#101c23` deep water · `#1a2630` slate ·
`#2f3f4a` steel shadow · `#8b99a5` steel · `#7f989c` stone · `#b8975a`
bronze · `#c9a86a` gold · `#e6dccb` parchment · `#6fd0b8` rune teal ·
`#d98e5c` ember.

Pixel: `#070b0f` ink · `#0a1218` night · `#101c23` deep water · `#1a2630`
slate · `#243640` slate light · `#2f3f4a` steel shadow · `#4e626d` steel ·
`#8b99a5` steel light · `#c0c7c8` bone · `#e6dccb` parchment · `#b8975a`
bronze · `#c9a86a` gold · `#6fd0b8` teal · `#3e8f8a` deep teal · `#d98e5c`
ember · `#8a452a` rust.
