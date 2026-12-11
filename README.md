# Skyrim rice — Hyprland

Two Skyrim-flavoured Hyprland rices, one repo:

- **realistic** — charcoal, cold steel, parchment and ember. Square corners,
  Cinzel display and Oswald menu type, generated hold landscapes, a word-wall lock.
- **pixel** — a 320x200 16-colour RPG rendered at 8x (2560x1600),
  Silkscreen type, a stone window frame, a black bar in a 2px stone frame,
  a pixel compass bar, pixel hold art, and a framed tray with pixel icons for
  common applets.

Both passes carry GTK 3/4 and Qt 5/6 chrome, themed cursors, Starship and
Fastfetch colours, a swaync OSD, clipboard history, and screenshots.

Hyprland 0.57 Lua config; Wayland only. Design intent, surface specs, and
verification: [SPEC.md](SPEC.md).

![realistic wallpaper](themes/realistic/assets/wallpapers/tundra.png)
![pixel wallpaper](themes/pixel/assets/wallpapers/tundra.png)

## Install

```sh
./install.sh realistic    # default
./install.sh pixel
```

The installer copies one theme into `~/.config`, stores **both** themes under
`~/.config/skyrim-rice/themes`, installs the bundled fonts into
`~/.local/share/fonts`, both cursor themes into `~/.local/share/icons`, and
writes the active theme to `~/.config/skyrim-rice/theme`. Existing `hypr`,
`rofi`, `waybar`, `swaync`, `wezterm`, `gtk-3.0`, `gtk-4.0`, `qt5ct`, `qt6ct`,
`starship.toml`, and `fastfetch` are replaced; back them up first.

Switch later without the repo:

```sh
~/.config/skyrim-rice/switch-theme.sh next
~/.config/skyrim-rice/switch-theme.sh realistic
~/.config/skyrim-rice/switch-theme.sh pixel
```

The live session binds `SUPER + Shift + T` to the same switch.

Packages (Arch):

```sh
sudo pacman -S --needed hyprland hyprpm waybar hyprpaper hyprlock hypridle rofi \
  wezterm grim slurp wl-clipboard cliphist swaync libnotify \
  playerctl wireplumber pipewire brightnessctl \
  network-manager-applet blueman pavucontrol \
  qt5ct qt6ct papirus-icon-theme python noto-fonts starship fastfetch
```

`mako` is retired in favour of `swaync`. After `swaync` is running, remove it:

```sh
sudo pacman -R mako
```

Keep `libnotify` and `jq`: the OSD and session helpers still use them.

The window frame is drawn by the `imgborders` plugin:

```sh
hyprpm update
hyprpm add https://codeberg.org/zacoons/imgborders
hyprpm enable imgborders
```

`foot` is optional: `scripts/terminal.sh` falls back to it (then kitty,
alacritty, or xterm) if WezTerm fails to launch.

Fonts are bundled, so the Nerd Font package is optional: Silkscreen, Cinzel,
Oswald, and JetBrains Mono are copied from `assets/fonts/`.

## What's in here

| Path | What |
|---|---|
| `themes/realistic/` | Cinzel/Oswald theme: Hyprland, bar, rofi, swaync, WezTerm, lock, wallpaper |
| `themes/pixel/` | pixel theme: same surfaces, Silkscreen, 16-colour art |
| `themes/*/.config/gtk-*` | GTK 3/4 CSS and settings per pass |
| `themes/*/.config/qt*ct` | Qt 5/6 colour schemes and fonts per pass |
| `themes/*/assets/cursors/` | Xcursor sets `skyrim-realistic`, `skyrim-pixel` |
| `assets/cursors/LICENSE` | CC BY attribution for the cursor art |
| `assets/fonts/` | Silkscreen + Cinzel + Oswald + JetBrains Mono (SIL OFL) |
| `assets/holds.json` | workspace → hold → scene map |
| `scripts/make_wallpaper.py` | procedural fallback for the eight realistic scenes |
| `scripts/make_pixel_art.py` | generates the pixel theme's wallpapers and lock word wall |
| `scripts/make_pixel_icons.py` | generates the 16x16 pixel tray icon overrides |
| `scripts/make_stone_rule.py` | cuts the bar rule and swaync edge from the chrome frame |
| `scripts/make_cursors.py` | converts the CC BY cursor art into both Xcursor themes |
| `scripts/osd.sh` | volume / mic / brightness OSD through swaync |
| `scripts/clipboard.sh` | cliphist history in the rofi journal |
| `scripts/bluetooth.sh` | Bluetooth device selector in the rofi journal |
| `scripts/screenshot.sh` | region, full-screen, and saved screenshots |
| `scripts/make_lock_art.py` | composites the realistic lock art per hold |
| `scripts/import_generated.py` | maps art in `generated/` onto the realistic contract |
| `scripts/hold.py` | names the active hold, swaps its wallpaper, points the lock at its scene |
| `switch-theme.sh` | live theme switch used by the installed copy |
| `install.sh` | deployment |
| `test/run-container.sh` | nested Hyprland smoke test in a rootless container |
| `test/NESTED-HYPRLAND.md` | runbook: nested Hyprland and screenshots without a TTY switch |
| `PROMPTS.md` | external image-generation prompts |
| `out/` | current screenshots used by the README |

## Controls

| Keys | Action |
|---|---|
| `SUPER` + `Return` | wezterm |
| `SUPER` + `R` | rofi applications |
| `SUPER` + `Tab` | rofi window switcher |
| `SUPER` + `Shift` + `R` | rofi shouts (lock, suspend, logout, reboot) |
| `SUPER` + `Shift` + `K` | keybindings page (or click the `?` on the bar) |
| `SUPER` + `Shift` + `T` | switch realistic ↔ pixel |
| `SUPER` + `Shift` + `V` | clipboard history in rofi |
| `SUPER` + `L` | lock screen |
| `SUPER` + `Q` / `M` | close window / exit Hyprland |
| `SUPER` + `F` | fullscreen |
| `SUPER` + `V` | toggle float |
| `SUPER` + `1..8` | switch hold |
| `SUPER` + `Shift` + `1..8` | move window to hold |
| `SUPER` + `S` / `Shift` + `S` | scratchpad / send to scratchpad |
| `SUPER` + arrows | focus / `Shift` moves |
| `Print` | region screenshot → clipboard |
| `Shift` + `Print` | full screenshot → clipboard |
| `SUPER` + `Print` | save screenshot to `~/Pictures/Screenshots` |

## App chrome

GTK 3/4 and Qt 5/6 apps get the pass palette and type through per-theme
configs. The session sets `XCURSOR_THEME`, `QT_QPA_PLATFORMTHEME=qt5ct`,
`QT_QPA_PLATFORMTHEME_QT6=qt6ct`, and `GTK_THEME=Adwaita:dark`; new windows
pick up a live switch. Already-running GTK/Qt apps keep their old colours
until restarted — a toolkit reload is outside the compositor's control.

If a desktop XSETTINGS daemon is still running (for example, after launching
this session from KDE), it can override the GTK theme and font from
`settings.ini`; the per-theme CSS still loads. A native Hyprland login has no
XSETTINGS daemon and uses the files directly.

The display manager runs before the session and is not themed. Every native
window edge is the generated 9-slice stone frame, drawn by the `imgborders`
Hyprland plugin from `themes/*/assets/chrome/grand-frame.png`, installed to
`~/.config/hypr/assets/grand-frame.png`. `border_size` is 0 and both border
colours are transparent, so only the stone frame marks the edge. The bar is
black with a 1px stone rule cut from the frame; the tray, menus, and
tooltips keep their 2px steel rules, and the launcher's outer edge is its
journal plate, cut from the same frame. The battery and Bluetooth dialogs use
a plain 9-slice of that frame instead of the journal cover. SwayNC
notifications reuse the frame's inner lip as a 1px stone rule; critical
urgency switches that rule to ember. The GTK theme's global 1px outline is
disabled inside SwayNC, so the stone rule is the only notification edge.
Bronze survives as a text and selection accent, never as a panel border.

Because the plugin draws the decoration, it covers native Wayland clients:
GTK, Qt, and WezTerm alike. XWayland clients are not decorated; rofi therefore
carries its own plate. Rofi runs through `scripts/rofi-x11.sh` as a managed
XWayland toplevel instead of an override-redirect popup; the `rofi-journal`
window rule floats, centers, and sizes it, and `rofi/journal.png` supplies the
same carved edge inside the window. The launcher and session menus keep the
journal cover; the battery and Bluetooth dialogs use `rofi/frame.png`, a plain
9-slice of the same `grand-frame.png`, so they match native windows and the
Wi-Fi editor. Without the plugin the built-in 2px border is the fallback;
rofi keeps its plate.

## Tray
Waybar's tray gets a 2px steel frame, a square hover state, and a themed
black menu (Oswald for realistic, Silkscreen for pixel) inside a steel border.
The NetworkManager and Blueman tray applets are retired: `switch-theme.sh`
masks `blueman-applet.service`, and neither applet autostarts, so no applet
icon idles in the tray. The tray still holds ordinary SNI apps. Both themes
remap the tray icons: realistic uses bronze line art generated by
`scripts/make_realistic_icons.py`; pixel uses 16x16 pixel icons generated by
`scripts/make_pixel_icons.py`. Known applets are udiskie, Steam, Discord,
Telegram, Spotify, Syncthing, Dropbox, CopyQ, and Remmina; unknown SNI apps
keep their own icon because Waybar cannot recolour arbitrary app-supplied
pixmaps.

The bar's network glyph opens `nm-connection-editor`, a floating Wayland
window that gets the stone frame from imgborders. The bluetooth glyph opens
`scripts/bluetooth.sh`, a rofi device selector (connect, disconnect, scan)
inside the plain stone frame used by native windows; the network icon carries
the SSID and signal in its tooltip. The volume module opens `pavucontrol` on
click and toggles mute on right-click; scroll adjusts the sink. `pavucontrol`
is in the package list above.

The bar's battery module is the battery surface: full/charging colours, a
tooltip, and a click that opens the themed power menu (`rofi/power.rasi`,
plain stone frame) with the live `n% · status` and Lock, Log out,
Suspend, Hibernate, Reboot, and Shut down. It is a bar module, not a tray
applet; there is no stock battery applet in the session.

## Holds and the lock

The eight holds own workspaces 1–8 and their scenes: tundra (Whiterun), marsh
(Morthal), pine (Falkreath), coast (Solitude), volcanic (Windhelm), autumn
(Riften), stone (Markarth), glacier (Winterhold).

`hold.py` swaps the wallpaper and points `lock.png` at the matching pre-baked
lock composite. The realistic lock therefore shows the current hold, not a
fixed scene. The pixel lock uses a transparent word wall over its live
desktop.

| Theme | Lock |
|---|---|
| realistic | `lock-<scene>.png` → `lock.png`; transparent arch, live scene visible dimmed |
| pixel | transparent `wordwall-1280x800.png` over the live desktop |

## Take it for a spin

**No host packages** — nested Hyprland in a rootless Arch container:

```sh
./test/run-container.sh
```

Builds `localhost/skyrim-rice-test` on first run, then opens a 1280x720
Hyprland window in the current Wayland session. Nothing outside the container
is written except the image. KDE's Meta shortcuts still win while nested, so
remap the nested bindings if needed:

```sh
SKYRIM_MOD=ALT ./test/run-container.sh
```

Then ALT+Return wezterm, ALT+R rofi, ALT+L lock, ALT+M exit. `SKYRIM_MOD`
accepts `SUPER`, `ALT`, or `CTRL`. Kill it with `Ctrl+C` in the launching
terminal, or `SUPER+M` if Hyprland has the keyboard.

**Real session** — install the packages above, then `./install.sh` and pick
Hyprland in your display manager. The TTY route (`Ctrl+Alt+F3`, run
`Hyprland`) leaves KDE out of the input path, so SUPER reaches Hyprland.

## Screenshots

Current nested Hyprland renders, 1280x720:

**realistic**

![realistic desktop](out/realistic-desktop.png)
![realistic terminal](out/realistic-terminal.png)
![realistic launcher](out/realistic-launcher.png)
![realistic notification](out/realistic-notification.png)
![realistic lock](out/realistic-lock.png)

**pixel**

![pixel desktop](out/pixel-desktop.png)
![pixel terminal](out/pixel-terminal.png)
![pixel launcher](out/pixel-launcher.png)
![pixel notification](out/pixel-notification.png)
![pixel lock](out/pixel-lock.png)

Realistic lock screenshot is the per-hold Solitude scene; pixel lock is
transparent over the live desktop.

## Art and regeneration

- The realistic wallpapers and lock scenes are original AI-generated art
  imported by `python3 scripts/import_generated.py`; the procedural scripts
  remain reproducible fallbacks.
- Both launcher plates are AI-generated with `google/gemini-nano-banana-3`.
  The realistic plate is colour-graded and carries a Cinzel/Garamond masthead
  and key hints; the pixel plate is quantised to the 16-colour palette and
  carries a Silkscreen masthead. Prompts: `PROMPTS.md`.
- The pixel art is generated by `python3 scripts/make_pixel_art.py --all`:
  320x200 scenes, 8x nearest-neighbour, 16 colours, no game assets.
- `python3 scripts/make_pixel_icons.py` rebuilds the 16x16 tray icon
  overrides in `themes/pixel/.config/waybar/icons/`.
- `python3 scripts/make_cursors.py` converts the CC BY Skyrim cursor art into
  `skyrim-realistic` and `skyrim-pixel`. The pixel set quantises to the
  16-colour palette and thresholds alpha; animated cursors keep their frames
  and timing. Source attribution: `assets/cursors/LICENSE`.
- `python3 scripts/make_lock_art.py` rebuilds all eight realistic lock
  composites. It overwrites `themes/realistic/assets/lock/lock-*.png`.
- Do not run a procedural generator after importing generated art unless you
  intend to replace it.
- External generation prompts: [PROMPTS.md](PROMPTS.md).

## Palette

Realistic: `#0a1218` night · `#101c23` deep water · `#1a2630` slate ·
`#2f3f4a` steel shadow · `#8b99a5` steel · `#7f989c` stone ·
`#b8975a` bronze · `#c9a86a` gold ·
`#e6dccb` parchment · `#6fd0b8` rune teal · `#d98e5c` ember.

Pixel: `#070b0f` ink · `#0a1218` night · `#101c23` deep water · `#1a2630` slate ·
`#243640` slate light · `#2f3f4a` steel shadow · `#4e626d` steel · `#8b99a5` steel
light · `#c0c7c8` bone · `#e6dccb` parchment · `#b8975a` bronze · `#c9a86a`
gold · `#6fd0b8` teal · `#3e8f8a` deep teal · `#d98e5c` ember · `#8a452a` rust.

## Verification

- `hyprland --verify-config` against both repository configs: zero errors.
- `hyprctl reload` applies the imgborders frame: image set, `sizes 307`,
  `scale 0.085`, built-in border 0, both border colours transparent; the frame
  renders around native windows. Rofi is XWayland and undecorated; the
  `rofi-journal` window rule floats and centers it (780x590 realistic /
  700x520 pixel) and `rofi/journal.png` carries the stone edge.
- The live 1920x1080 panel runs at monitor `scale = 1`; `scale = "auto"`
  resolved to 1.5 and enlarged every surface by 50%.
- Nested Hyprland renders both themes at 1280x720: waybar, hyprpaper,
  WezTerm, rofi, swaync, hold switching, and hyprlock.
- Realistic lock follows hold 4 (coast); pixel lock follows the live desktop.
- `hyprctl configerrors` empty and WezTerm runtime config errors empty in the
  nested runs.
- A throwaway XDG install and live switch of both themes complete without
  errors; `holds.json`, Waybar helpers, GTK/Qt config, Starship/Fastfetch and
  both cursor themes survive the swap.
- GTK4 reports `Silkscreen 10`, `skyrim-pixel`, dark mode and `Adwaita` from
  the installed settings in a clean nested session; GTK3 and GTK4 both load
  the theme CSS through `Gtk.CssProvider` with no parse errors.
- `libXcursor` loads all 55 cursor names in both themes; `qt5ct`/`qt6ct` load
  the 21-colour schemes through configparser.
- CLI helpers exercised with stubbed `wpctl`, `brightnessctl`, `grim`,
  `slurp`, `cliphist`, `rofi`, `wl-copy` and `notify-send`: OSD, clipboard
  history and region/full/save screenshots behave as documented.
- The VM sample is historical and was not re-run for this pass; the container
  render is the current visual contract. The nested chrome run mapped GTK3 and
  Qt6 windows but KDE's capture returned a black nested buffer, so chrome is
  verified by runtime settings/CSS load and the CLI harness, not a screenshot.
