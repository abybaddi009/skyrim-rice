# Skyrim rice - Hyprland

A Skyrim-flavoured Hyprland rice: charcoal, cold steel, parchment and ember;
Cinzel/Oswald display type, generated hold landscapes, a carved-stone Atlas
of Holds, a journal launcher, and a live video-frame lock.

The shell chrome is one Quickshell process: compass bar with a Winamp-style
media visualizer and microphone mute indicator, compact MPRIS media pane, OSD,
notifications, Tamrielic calendar, control center with quantized brightness
and inline Wi-Fi/Bluetooth, Atlas of Holds, The Book of Fate journal, and the
session lock. Hyprland 0.57 Lua config, WezTerm, SDDM login gate, GTK/Qt
chrome, cursor set, Starship/Fastfetch colours, clipboard history, and
screenshots complete the rice. Wayland only. Details: [SPEC.md](SPEC.md).

## Screenshots

Live 1920x1080 captures.

![desktop](out/quickshell-desktop.png)
![media controls](out/quickshell-media.png)
![journal](out/quickshell-journal.png)
![keys](out/quickshell-keys.png)
![atlas of holds](out/quickshell-atlas.png)
![control center](out/quickshell-control-center.png)
![calendar](out/quickshell-calendar.png)
![lock screen](out/quickshell-lock.png)

## Install

```sh
./install.sh
```

The installer copies the theme into `~/.config`, keeps an installed copy under
`~/.config/skyrim-rice/themes`, installs the bundled fonts and cursor theme,
and replaces existing `hypr`, `quickshell`, `wezterm`, `gtk-3.0`, `gtk-4.0`,
`qt5ct`, `qt6ct`, `kdeglobals`, `starship.toml`, and `fastfetch`; back them up
first. Retired shell config directories and an old lock config are removed
during the migration. If a live Hyprland session is running with Quickshell,
the installer reloads Hyprland and restarts Quickshell so the copied config
takes effect immediately.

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
sudo pacman -S --needed hyprland hyprpm quickshell hyprpaper hypridle \
  wezterm dolphin ffmpeg grim slurp wl-clipboard cliphist libnotify zenity \
  brightnessctl playerctl wireplumber pipewire \
  networkmanager bluez-utils blueman jq python procps-ng \
  qt5ct qt6ct papirus-icon-theme noto-fonts starship fastfetch
```

`hyprlock` is optional only as an emergency fallback if Quickshell is
unavailable; the shell lock is Quickshell's `WlSessionLock`. `mako` is
retired: `sudo pacman -R mako` if it is still installed.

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

## Quickshell shell

One `quickshell` config (`themes/realistic/.config/quickshell/`, installed at
`~/.config/quickshell/`) owns every shell surface:

- **Bar** — 32px top layer surface with eight workspace cells labelled in
  persistent Roman numerals I-VIII (active gold numeral/marker; hover shows
  the hold name and clicking activates it), centered `◆ HOLD` wordmark,
  Tamrielic date (click for calendar), clock, tray icons, microphone indicator
  (visible only while an app records; click toggles source mute), and settings
  cog (click for control center). A Winamp-style media visualizer appears next
  to the hold name only while a player is playing; clicking it toggles the
  media pane.
- **Media pane** — compact centered pane under the bar for the active MPRIS
  player: track title/artist, elapsed/total time, seek bar, play, pause, stop,
  next, and volume slider.
- **OSD** — lower-third stone/ink panel with 24-segment bars for volume,
  microphone, brightness, and muted states. Media and brightness keys apply
  the change and send `skyrim showOsd` IPC.
- **Notifications** — Quickshell notification server with a top-right stack,
  urgency stone edges (low steel-blue, normal stone, critical ember), inline
  actions, and timeouts.
- **Calendar** — carved-stone month grid with gold today highlight, month/year
  navigation, Tamrielic date, and moon phase.
- **Control center** — live volume/mic/brightness sliders and mute toggles,
  battery state, and inline Wi-Fi and Bluetooth views: scan, network/device
  lists, PSK entry, radio power, and connect/disconnect for each. The
  brightness slider is quantized to the backlight's raw levels and displays
  the real percentage reported by the panel.
- **Atlas of Holds** — centered carved-stone surface with the eight-hold rail,
  crossfaded hero preview, compass, hold motto, cover/contain/tile fit cycle,
  custom image browsing, and per-workspace assignment/override persistence.
- **Journal / The Book of Fate** — centered `chrome/journal.png` plate inside
  the stone frame with modes: apps (`RUN`), window switcher (`WINDOWS`), shouts
  (`SHOUTS`: lock/suspend/logout/reboot), live keybind cheatsheet (`KEYS`),
  and clipboard history (`CLIP`). Keyboard, mouse, and Tab/Shift+Tab work.
- **Lock** — Quickshell `WlSessionLock` with 1 fps lockframe crossfade (or the
  active hold's lock composite/wordwall fallback), Cinzel clock, Tamrielic
  date, stone password channel, PAM authentication, inline auth states, and a
  Caps Lock cue. No unlock IPC exists; only a successful PAM conversation
  clears the lock.

IPC target `skyrim` is available from the session:

```sh
qs ipc show                                    # list IPC targets/methods
qs ipc call skyrim getState
qs ipc call skyrim openPanel calendar          # calendar | control-center | media | atlas
qs ipc call skyrim openPanel control-center
qs ipc call skyrim openPanel media
qs ipc call skyrim openJournal keys            # drun | windows | shouts | keys | clipboard
qs ipc call skyrim setControlView wifi         # home | wifi | bluetooth
qs ipc call skyrim showOsd volume 50
qs ipc call skyrim closePanel
qs ipc call skyrim lock
```

From the repo checkout add `-p themes/realistic/.config/quickshell` to `qs`
and launch with `quickshell -p themes/realistic/.config/quickshell`.

Tray icons use generated bronze line art from `assets/icons/`; unknown SNI
icons keep their own art. NetworkManager and Blueman applets are retired.

## Chrome

GTK/Qt apps get the palette and type through theme configs; new windows pick
up changes, running toolkits keep their old colours until restarted. Every
native toplevel uses the generated 9-slice stone frame drawn by `imgborders`
from `themes/realistic/assets/chrome/grand-frame.png`. `border_size` is 0 and
both border colours are transparent.

Quickshell layer surfaces paint their own carved-stone frame with `StoneFrame`
and `assets/chrome/grand-frame.png`; the layer color stays transparent outside
the frame silhouette. The bar has a 1px stone rule (`chrome/stone-rule.png`),
notifications/OSD use the stone edge strips (`chrome/stone-edge*.png`), and
the Journal sits on `chrome/journal.png`. Bronze stays a text and selection
accent, never a panel border.

## Holds and the lock

Workspaces I–VIII map to Whiterun/tundra, Morthal/marsh, Falkreath/pine,
Solitude/coast, Windhelm/volcanic, Riften/autumn, Markarth/stone, and
Winterhold/glacier. `hold.py` swaps the wallpaper. `SUPER+Shift+W` opens
**The Atlas of Holds** as a transparent Quickshell layer surface: the scene
shows through outside the carved frame, and inside are the eight-hold rail
(labelled I–VIII), a live hero preview, a compass, and a fit cycle. Choose
with the arrows, the rail, or keys `1`-`8`, then press `Enter` (or the gold
plate) to assign that hold to the current workspace. The atlas writes the
hold map and runtime hold state, so switching
away and back re-applies the chosen scene; the bar, compass and lock follow.
`B` or the `BROWSE` plate opens a file chooser for your own PNG, JPEG or WebP;
the image is copied under `~/.config/skyrim-rice/wallpapers/custom/` and
recorded per workspace in `~/.config/skyrim-rice/wallpaper-overrides.json`.
`hold.py` applies that override on workspace changes, so it persists like a
hold; selecting any of the eight holds clears it. The rail stays the eight
holds. Press `Esc` to close without assigning.

The Quickshell lock cycles 1 fps frames extracted by `scripts/make_lock_frames.sh`
from `assets/Skyrim Final Hd Live Wallpaper_1080p.mp4`, cross-faded over 0.5 s;
the SDDM greeter runs its own QML loop over the same frames. Without frames,
the lock falls back to the active hold's composite/wordwall art and then the
theme colour. With Caps Lock on, the lock and login gate show an ember
`CAPS LOCK` cue under the password field (`scripts/caps-lock.sh` mirrors the
keyboard LED, or the compositor state on keyboards that have none). If the
lock screen stalls (for example after a VT switch), `SUPER` + `Shift` + `L`
restarts it with a clean input state via `scripts/recover-lock.sh`. Hyprland's
`misc:allow_session_lock_restore` is enabled so a killed locker cannot leave
the session permanently locked. `hypridle` locks through `qs ipc call skyrim
lock` and keeps `|| hyprlock` only as an emergency fallback.

## Controls

| Keys | Action |
|---|---|
| `SUPER` + `Return` | terminal |
| `SUPER` + `E` | file manager (Dolphin) |
| `SUPER` + `R` | Journal: applications |
| `SUPER` + `Tab` | Journal: window switcher |
| `SUPER` + `Shift` + `W` | Atlas of Holds (rail, preview, fit, assign, own image) |
| `SUPER` + `Shift` + `R` | Journal: shouts (lock, suspend, logout, reboot) |
| `SUPER` + `Shift` + `K` | Journal: keybindings page |
| `SUPER` + `Shift` + `V` | Journal: clipboard history |
| `SUPER` + `L` | lock screen |
| `SUPER` + `Shift` + `L` | restart the lock screen (recovery while locked) |
| `SUPER` + `Q` / `M` | close window / exit Hyprland |
| `SUPER` + `F` | fullscreen |
| `SUPER` + `V` | toggle float |
| `SUPER` + `1..8` | switch hold (I–VIII) |
| `SUPER` + `Shift` + `1..8` | move window to hold (I–VIII) |
| `SUPER` + `S` / `Shift` + `S` | scratchpad / send to scratchpad |
| `SUPER` + arrows | focus; add `Shift` to move |
| `Print` | region screenshot -> clipboard |
| `Shift` + `Print` | full screenshot -> clipboard |
| `SUPER` + `Print` | save screenshot to `~/Pictures/Screenshots` |
| Media/brightness keys | adjust audio, microphone, brightness + Quickshell OSD |

## What's in here

| Path | What |
|---|---|
| `themes/realistic/.config/quickshell/` | Quickshell shell: bar, overlays, panels, journal, lock |
| `themes/realistic/.config/hypr/` | Hyprland Lua config, hyprpaper, hypridle |
| `themes/realistic/.config/gtk-*`, `qt*ct`, `kdeglobals` | GTK 3/4 and Qt 5/6 chrome |
| `themes/realistic/.config/wezterm/`, `starship.toml`, `fastfetch/` | terminal and CLI chrome |
| `themes/realistic/assets/` | wallpapers, lock art, UI art, tray icons, chrome art, cursors |
| `themes/realistic/sddm/` | SDDM login theme: clock, date, password channel, caps cue |
| `scripts/` | runtime helpers (`hold.py`, `keys.sh`, `clipboard.sh`, `screenshot.sh`, `terminal.sh`, `load-plugins.sh`, `caps-lock.sh`, `recover-lock.sh`, `sddm-theme.sh`, `skyrim-date.py`, `make_lock_frames.sh`) and art generators |
| `assets/` | fonts, cursor art, holds map, WezTerm engine |
| `install.sh` | deployment |
| `test/run-container.sh` | nested Hyprland smoke test |
| `QUICKSHELL.md` | Quickshell conversion design log and phase history |
| `SPEC.md`, `PROMPTS.md` | design intent and external art prompts |
| `out/` | final screenshots used by this README |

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
  `generated/ui/`). The controls, calendar and journal read the installed
  copies from `themes/realistic/assets/ui/`.
- Tray icons: `python3 scripts/make_realistic_icons.py` writes
  `themes/realistic/assets/icons/`. Chrome strips: `python3
  scripts/make_stone_rule.py` writes `assets/chrome/stone-rule.png` and
  `stone-edge*.png`.
- Lock frames: `scripts/make_lock_frames.sh` extracts the 1 fps frames from
  `assets/Skyrim Final Hd Live Wallpaper_1080p.mp4` for the lock.
  The per-hold lock composites from `python3 scripts/make_lock_art.py`
  remain in the repo as the frame-less lock fallback.
- Journal plate and external generation prompts: [PROMPTS.md](PROMPTS.md).
- Do not run a procedural generator over imported generated art unless you
  intend to replace it.

## Palette

`#070b0f` night · `#101c23` deep water · `#1a2630` slate · `#2f3f4a` steel
shadow · `#8b99a5` steel · `#7f989c` stone · `#b8975a` bronze · `#c9a86a`
gold · `#e6dccb` parchment · `#6fd0b8` rune teal · `#d98e5c` ember.
