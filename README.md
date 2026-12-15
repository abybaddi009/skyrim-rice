# Skyrim rice - Hyprland

A Skyrim-flavoured Hyprland rice: charcoal, cold steel, parchment and ember;
Cinzel/Oswald display type, generated hold landscapes, a carved-stone wallpaper
atlas, and a live video-frame lock.

It ships GTK 3/4 and Qt 5/6 chrome, Papirus-Dark icons, the themed cursor set,
Starship/Fastfetch colours, a swaync OSD, clipboard history, a control center,
a calendar, and screenshots. Hyprland 0.57 Lua config; Wayland only. Details:
[SPEC.md](SPEC.md).

## Screenshots

Live 1920x1080 captures.

![desktop](out/realistic-desktop.png)
![launcher](out/realistic-launcher.png)
![control center](out/realistic-control-center.png)
![calendar](out/realistic-calendar.png)
![wallpaper atlas](out/atlas-realistic.png)

## Install

```sh
./install.sh
```

The installer copies the theme into `~/.config`, keeps an installed copy under
`~/.config/skyrim-rice/themes`, installs the bundled fonts and cursor theme,
and replaces existing `hypr`, `rofi`, `waybar`, `swaync`, `wezterm`,
`gtk-3.0`, `gtk-4.0`, `qt5ct`, `qt6ct`, `kdeglobals`, `starship.toml`, and
`fastfetch`; back them up first.

The installer also installs the SDDM login theme under
`/usr/share/sddm/themes` and selects it through
`/etc/sddm.conf.d/skyrim-rice.conf`. Both steps use sudo; the new login screen
appears at the next logout. If SDDM is not installed, the system
step is skipped and the rice still installs. To refresh it manually:

```sh
sudo ~/.config/skyrim-rice/scripts/sddm-theme.sh install
sudo ~/.config/skyrim-rice/scripts/sddm-theme.sh select
```

The login theme cross-fades the same 1 fps lock frames (copied in by
`sddm-theme.sh`); without extracted frames it falls back to its static
background.

On a multi-user machine the name line above the password channel becomes a
`‹ … ›` selector: click it, or press `Up`/`Down` while the field has focus.
`Tab`/`Shift+Tab` cycle sessions; the bottom-left session line is also clickable.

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

WezTerm ships with the rice palette (`Skyrim`); the type and the tab bar are
chosen per machine at install time. The palette uses
`assets/wezterm/engine.lua`, installed next to the config.

```sh
./install.sh --font-pick              # choose the terminal family
./install.sh --font 'Victor Mono Nerd Font'
./install.sh --tabbar-list            # previews for every separator and style
./install.sh --tabbar-pick            # choose both interactively
./install.sh --tabbar-separator rule --tabbar-style flat
```

The first interactive install asks for both when no choice is saved yet. The
choice lives in `$XDG_CONFIG_HOME/wezterm/font.lua` and `tabbar.lua`, never in
the repo.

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

Tray icons use generated bronze line art; unknown SNI icons keep their own
art. NetworkManager and Blueman applets are retired.

## Chrome

GTK/Qt apps get the palette and type through theme configs; new windows pick
up changes, running toolkits keep their old colours until restarted. Every
native toplevel, the control center, and the calendar use the generated
9-slice stone frame drawn by `imgborders` from
`themes/realistic/assets/chrome/grand-frame.png`. `border_size` is 0 and both
border colours are transparent. The bar has a 1px stone rule, the launcher is
its journal plate, and swaync notifications use the frame lip (steel for low,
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
override on workspace changes, so it persists like a hold;
selecting any of the eight holds clears it. The rail stays the eight holds.
Press `Esc` to close without assigning. The lock and login gate cycle
1 fps frames from `assets/Skyrim Final Hd Live Wallpaper_1080p.mp4`, cross-faded
over 0.5 s (hyprlock's `reload_cmd` drives the lock; the greeter runs its own
QML loop).
With Caps Lock on, the lock and the login gate show an ember `CAPS LOCK`
cue under the password field (`scripts/caps-lock.sh` mirrors the keyboard
LED, or the compositor state on keyboards that have none). If the lock screen
stalls (for example after a VT switch),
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
| `themes/realistic/.config/gtk-*`, `qt*ct` | GTK 3/4 and Qt 5/6 chrome |
| `themes/realistic/assets/` | wallpapers, lock art, transparent UI art, icons, cursors, stone frames |
| `themes/realistic/sddm/` | SDDM login theme: clock, date, password channel, caps cue |
| `scripts/` | the Atlas of Holds wallpaper picker, control center, calendar, OSD, Wi-Fi/Bluetooth, clipboard, SDDM installer, hold helpers, art generators |
| `assets/` | fonts, cursor art, holds map, WezTerm engine |
| `install.sh` | deployment |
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

- Wallpapers (and the retained per-hold lock composites) are imported by
  `python3 scripts/import_generated.py`; the lock frames are extracted from
  the bundled live wallpaper. Procedural generators remain reproducible
  fallbacks.
- Cursors: `python3 scripts/make_cursors.py`; source attribution is in
  `assets/cursors/LICENSE`.
- UI icons, filigree, hold sigils, constellations, weather and moon phases:
  `python3 scripts/make_ui_art.py` (transparent PNGs plus
  `manifest.json`; `--family`, `--verify`, model sources cached in
  `generated/ui/`). The connection panes and calendar read the installed
  copies from `themes/realistic/assets/ui/`.
- Lock frames: `scripts/make_lock_frames.sh` extracts the 1 fps frames from
  `assets/Skyrim Final Hd Live Wallpaper_1080p.mp4` for the lock.
  The per-hold lock composites from `python3 scripts/make_lock_art.py`
  remain in the repo but the lock no longer links them.
- Launcher plates and external generation prompts: [PROMPTS.md](PROMPTS.md).
- Do not run a procedural generator over imported generated art unless you
  intend to replace it.

## Palette

`#0a1218` night · `#101c23` deep water · `#1a2630` slate · `#2f3f4a` steel
shadow · `#8b99a5` steel · `#7f989c` stone · `#b8975a` bronze · `#c9a86a`
gold · `#e6dccb` parchment · `#6fd0b8` rune teal · `#d98e5c` ember.
