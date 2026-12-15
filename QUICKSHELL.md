# Quickshell rice - implementation plan

Status: complete. Phases 1–7 are finished; this document is the design
contract, phase log, and screenshot index for the Quickshell shell.

Runtime baseline verified on 2026-12-15:

- Hyprland 0.57.2 (Lua config), 1920x1080, Wayland session.
- Quickshell 0.3.2 (`/usr/bin/quickshell`, `/usr/bin/qs`); it warns that the
  package was built against Qt 6.12.0 while the system has Qt 6.12.1. Tests
  must check the Quickshell log for crashes or QML errors after every launch.
- `grim` is available for reference screenshots.
- At conversion start the live session ran `waybar`, `swaync`, `hyprpaper`
  and the old GTK/rofi surfaces lived in `~/.config`. Phase 7 removed those
  legacy repository/installer surfaces; Quickshell now owns the shell.

## 1. Goal and design language

Keep the realistic Skyrim rice visual language while moving the shell chrome to
one QML process:

- Palette: night `#070b0f`, deep water `#101c23`, slate `#1a2630`, steel
  shadow `#2f3f4a`, steel `#8b99a5`, stone `#7f989c`, bronze `#b8975a`,
  gold `#c9a86a`, parchment `#e6dccb`, rune teal `#6fd0b8`, ember `#d98e5c`.
- Type: Cinzel (display/wordmark), Oswald (body/controls), EB Garamond
  (secondary italic accents), JetBrains Mono (terminal only). No rounded
  corners. Hard 1-2px rules. Square panels, hairlines, carved-stone frames.
- Motion: heavy ease-out, no bounce, short fades/slides. No continuous
  full-screen blur or video decoding unless justified.
- Reuse existing repo art: `assets/ui/*`, `assets/chrome/grand-frame.png`,
  `assets/wallpapers/*`, `assets/holds.json`, `assets/chrome/journal.png`,
  `assets/chrome/stone-edge*.png`, `assets/chrome/stone-rule.png`, and
  `assets/icons/*`.
- Never invent a second visual language. Panels read as stone/ink/parchment
  surfaces from the same world.
- Framed surfaces must stay transparent outside the carved stone silhouette:
  set the layer-window color transparent, draw the dark interior only inside
  `StoneFrame`'s inner edge (31px inset), and never paint an opaque rectangle
  across the full layer surface. Applies to Calendar, Control Center, Atlas,
  and Journal.

## 2. Historical replacement matrix (pre-Quickshell -> final)

This table records what each surface replaced; Phase 7 deleted the legacy
config directories, scripts, and lock config.

| Surface | Historical implementation | Final |
|---|---|---|
| Top bar | Waybar (`themes/realistic/.config/waybar/`) | Quickshell `Bar/Bar.qml` |
| OSD | `scripts/osd.sh` -> `swaync` | Quickshell `Overlays/Osd.qml` + IPC |
| Notifications | swaync | Quickshell `NotificationServer` + `Overlays/Notifications.qml` |
| Calendar | GTK4 `scripts/calendar.py` | Quickshell `Panels/CalendarPanel.qml` |
| Control center | GTK4 `scripts/control_center.py` | Quickshell `Panels/ControlCenterPanel.qml` |
| Wi-Fi / Bluetooth dialogs | GTK4 `scripts/connect_dialog.py` | Quickshell inline panel views |
| Atlas of Holds | GTK4 `scripts/wallpicker.py` | Quickshell `Panels/AtlasPanel.qml` |
| Launcher / shouts / keys / clipboard | rofi + scripts | Quickshell `Panels/JournalPanel.qml` |
| Lock screen | `hyprlock` + `lock-frames.sh` | Quickshell `WlSessionLock` + `Lock/` (phase 6) |
| SDDM login | `themes/realistic/sddm/` QML | Keep SDDM; share visual tokens only |
| Hyprland, hyprpaper, hypridle | compositor daemons | Keep |

Old configs/scripts stayed in the tree through phase 6 so earlier phases
could be tested and reviewed without a risky simultaneous cleanup. Phase 7
completed the cutover and removed them.

## 3. QML architecture

Source directory: `themes/realistic/.config/quickshell/`.
Installed directory: `~/.config/quickshell/` (Quickshell detects
`shell.qml` there as the default config).

```text
themes/realistic/.config/quickshell/
  shell.qml                 ShellRoot: singletons, IpcHandler, surface host
  Core/
    Theme.qml               palette, fonts, metrics, motion constants
    Paths.qml               repo/installed asset and script path resolution
    Holds.qml               holds.json model, active workspace/hold, switching
    ShellState.qml          open panel, journal mode, panel subviews
  Components/
    StoneFrame.qml          9-slice Image carved-stone frame (31px inset)
  Bar/
    Bar.qml                 top PanelWindow + module layout
    Compass.qml             eight workspace cells with persistent Roman numerals I-VIII, active gold marker, hover hold label
    MediaModule.qml         Winamp-style MPRIS visualizer; click toggles media pane
    MicModule.qml           recording-source indicator, click toggles microphone mute
    TrayModule.qml          StatusNotifier items and menu
  Overlays/
    Osd.qml                 volume/mic/brightness OSD
    Notifications.qml       popup stack + server
  Panels/
    PanelOverlay.qml        transparent full-screen panel host
    CalendarPanel.qml       Tamrielic calendar + moon phase
    ControlCenterPanel.qml  sliders, radios, Wi-Fi/Bluetooth rows
    MediaPanel.qml          compact MPRIS pane: play/pause/stop/next, seek, volume
    WifiView.qml            inline Wi-Fi scan/connect
    BluetoothView.qml       inline Bluetooth scan/connect
    AtlasPanel.qml          transparent Atlas of Holds
    JournalPanel.qml        apps / windows / shouts / keys / clipboard
    Command.qml             async process helper
    StoneButton.qml         square stone button
    StoneSlider.qml         square stone slider
    StoneSwitch.qml         square stone switch
  Lock/
    LockView.qml            shared lock rendering (preview and locked surface)
    LockController.qml      PAM + frame loop + caps cue
    LockPreview.qml         SKYRIM_LOCK_PREVIEW overlay
```

Shared singleton contracts (names are stable across phases):

- `Theme`: `night`, `deep`, `slate`, `steelShadow`, `steel`, `stone`, `bronze`,
  `gold`, `parchment`, `teal`, `ember`, `fontDisplay`, `fontBody`,
  `fontAccent`, `motionDuration`, `motionEase`. Use Qt color values; do not
  even duplicate palette literals in surface files.
- `Paths`: resolve both repo runs (`qs -p themes/realistic/.config/quickshell`)
  and installed runs (`~/.config/quickshell`). Expose `storeRoot`, `themeRoot`,
  `assetsRoot`, `scriptsRoot`, `holdsJson`, `overridesJson`, `cacheRoot`, and
  `asset(rel)` / `script(rel)` helpers. Installed assets live under
  `~/.config/skyrim-rice/themes/realistic/assets/`; installed scripts under
  `~/.config/skyrim-rice/scripts/`. Repo paths resolve relative to
  `Quickshell.shellDir`.
- `Holds`: loads `assets/holds.json` (8 holds: id, name, scene, motto,
  compass, etc.), tracks active workspace/hold from Hyprland (service or
  `hyprctl`), exposes `holds`, `activeWorkspace`, `activeHold`, `currentScene`,
  `activateWorkspace(id)`, `refresh()`, and wallpaper application helpers.
  Must not crash when `holds.json` is absent; use a safe empty fallback.
- `ShellState`: `activePanel` (`""`, `"calendar"`, `"control-center"`,
  `"atlas"`, `"journal"`), `journalMode` (`"drun"`, `"windows"`, `"shouts"`,
  `"keys"`, `"clipboard"`), `controlView` (`"home"`, `"wifi"`,
  `"bluetooth"`), `togglePanel(name)`, `openPanel(name)`, `closePanel()`,
  `openJournal(mode)`. Opening a panel replaces any other open panel.
- IPC target `skyrim` (Quickshell `IpcHandler`) at minimum:
  `openPanel(name)`, `togglePanel(name)`, `closePanel()`,
  `openJournal(mode)`. Phase 2 adds `showOsd(kind, value)` and direct action
  helpers. Phase 6 adds `lock()`; never expose an unlock IPC method.
  Test with `qs ipc -p themes/realistic/.config/quickshell call skyrim <fn> ...`
  from the repo, or `qs ipc call skyrim <fn> ...` when installed.

Singletons may use `pragma Singleton` + `qmldir` or an equivalent Quickshell
pattern, but must be imported cleanly by every file and work from both the repo
path and the installed path.

## 4. Phase plan and acceptance

The deliverables and results in this section are the historical conversion
log, kept for design history. Files or surfaces named there that were
retired in Phase 7 are historical context only; the final runtime is the
Phase 7 state.

Screenshots are reference artifacts under ignored `out/` unless later noted.
Every phase agent must:

1. Implement and test its phase in the workspace; do not commit.
2. Launch from the repo path with `quickshell -p
   themes/realistic/.config/quickshell`, inspect the full log for QML errors,
   and take the named screenshot(s) with `grim`.
3. Test interactions through Quickshell IPC (`qs ipc -p ... call skyrim ...`)
   and, where safe, Hyprland state changes.
4. Stop its test Quickshell process and restore the original live session
   processes during the pre-cutover phases; Phase 7 retired those legacy
   processes and Quickshell is the live shell.
5. Report files changed, commands run, log results, and screenshot paths.
6. Never modify the real `~/.config` during phase testing; use repo paths and
   temporary backups for runtime state (`~/.config/hypr/holds.json`, overrides)
   if a test needs writes. Restore any user runtime state after testing.

### Phase 1 - Foundation and compass bar [x]

Deliver:

- `shell.qml` + `Core/Theme.qml`, `Paths.qml`, `Holds.qml`,
  `ShellState.qml`, `Components/StoneFrame.qml`, `Bar/Bar.qml`, plus modular
  bar pieces (`Compass`, media, tray).
- `IpcHandler` target `skyrim` with the panel/journal functions above.
- Bar: 32px top layer surface, full width, night background, 1px stone rule,
  eight workspace cells showing persistent Roman numerals I-VIII based on
  workspace/hold id with the active workspace/hold marked in gold, hover hold
  name and click activation, active hold name/wordmark centered
  (`◆ WHITERUN` style), Tamrielic date (computed locally,
  matching `scripts/skyrim-date.py`), clock `HH:MM`, Winamp-style media
  visualizer only while a player is playing (click opens the compact
  playback pane), tray icons (map known app IDs to existing icons, fallback to
  theme icon), settings cog. Hover/active states use gold/bronze; no rounding.
  Clicking date/cog calls `ShellState` (panels arrive in later phases).
- Hyprland autostart starts Quickshell instead of the legacy bar; `install.sh`
  copies the `quickshell` config directory and adds `quickshell` to package
  hints. Keep legacy bar files until phase 7.
- Test: bar renders at 1920x1080, no QML errors/warnings in log; switching
  workspaces updates the active hold/marker; `qs ipc ... openPanel calendar`
  changes state without errors; media/tray absence is graceful.

Screenshot: `out/qs-phase1-bar.png`.

Result (2026-12-15): Implemented the Quickshell foundation singletons, stone
frame helper, IPC target `skyrim`, and 32px bar (eight workspace cells with
persistent Roman numerals I-VIII, active gold marker and gold numeral, hover
hold-name label, click activation, `◆ HOLD` wordmark, Tamrielic date,
clock, graceful media/tray modules, tray icon mapping, cog, 1px stone rule;
Phase 7 finalized the cell labels as Roman numerals I-VIII sized to fit
without clipping). Verified repo launch (`-p`) and a temporary-HOME
installed-style launch, hold I↔V updates the active hold and marker, IPC
panel/journal state transitions, and a missing-assets launch without crashing;
the only log warning is the expected Qt 6.12.0/6.12.1 package-build notice.
Hyprland autostart now starts `quickshell`; `install.sh` copies `quickshell`
and lists the package hint.

### Phase 2 - OSD and notifications [x]

Deliver:

- `Overlays/Osd.qml`: layer-shell centered lower-middle OSD, square stone/ink
  panel, 1px rule; volume (with mute state), microphone mute, and brightness
  bars; auto-hide. `IpcHandler` methods `showOsd(kind, value)` plus direct
  media/brightness action IPC used by Hyprland bindings.
- `Overlays/Notifications.qml`: `NotificationServer`, top-right popup stack
  below the bar, max visible stack, close button, urgency styles (low
  steel-blue, normal stone, critical ember), inline actions, timeout handling.
- Media/brightness keys perform `wpctl`/`brightnessctl` changes and send
  Quickshell IPC directly, so they keep working if the shell restarts.
- Hyprland autostart stops any legacy notification daemon; Quickshell owns
  notifications.
- Test with `notify-send` normal/critical/low and `qs ipc ... showOsd ...`
  (also test actual volume/brightness keys if safe, restoring values). Verify
  no second notification daemon conflict.

Screenshots: `out/qs-phase2-notifications.png`, `out/qs-phase2-osd.png`.

Result (2026-12-15): Implemented `Overlays/Osd.qml` (lower-third square stone/ink panel with 1px stone art rule, icon, Oswald label/value, 24-segment bar, muted ember states, 1.4s auto-hide and coalesced updates) and `Overlays/Notifications.qml` (`NotificationServer` with tracked notifications, top-right 348px stack below the bar capped at 4 visible, stone-edge/low/critical borders, app icon/name, summary/body, close button, inline actions plus default click action, low 5s / normal 6s / critical sticky timeouts, replacement/expiry/close cleanup). Added `showOsd(kind, value)` to the `skyrim` IPC target while keeping the Phase 1 functions, wired the media/brightness key bindings to apply `wpctl`/`brightnessctl` directly and send Quickshell IPC (the temporary shell helper was removed in Phase 7), and removed legacy notification/bar daemons from the Hyprland autostart. Verified repo launch with the legacy daemons stopped (Quickshell owned `org.freedesktop.Notifications`), notify-send low/normal/critical and action notifications plus replacement/expiry/close, all OSD kinds and auto-hide, and media/brightness actions with volume/mic/brightness restored; only the expected Qt 6.12.0/6.12.1 package warning appears in the log.

### Phase 3 - Calendar and control center [x]

Deliver:

- `Panels/CalendarPanel.qml`: anchored below the bar, stone/journal surface;
  Tamrielic month/year, weekday grid, today highlighted gold, moon phase icon
  and name matching the Tamrielic calendar rules (bar/skyrim-date.py);
  previous/next month navigation;
  Esc and click-outside close.
- `Panels/ControlCenterPanel.qml`: anchored panel with live volume slider and
  mute, brightness slider, battery/state, mic mute, Wi-Fi row (status, radio
  switch, inline network list/scan/PSK connect), Bluetooth row (power, inline
  device list, connect/disconnect; pairing where supported). Use Quickshell
  services (`Quickshell.Networking`, `Quickshell.Bluetooth`, UPower, Pipewire)
  or `nmcli`/`bluetoothctl`/`wpctl`/`brightnessctl` via `Process` if a service
  is unreliable. Keep every action off the destructive path during tests.
- `ShellState.controlView` switches home/Wi-Fi/Bluetooth subviews; bar date
  and cog clicks toggle their panels; Esc/click-outside close.
- Test: calendar date matches `python3 scripts/skyrim-date.py`; volume and
  brightness slider changes take effect and restore; Wi-Fi and Bluetooth
  lists render real current state; no QML errors.

Screenshots: `out/qs-phase3-calendar.png`,
`out/qs-phase3-control-center.png`, and one subview screenshot if available.

Result (2026-12-15): Implemented the transparent overlay host
(`Panels/PanelOverlay.qml`), carved-stone 430x398 calendar (Gregorian grid,
gold today highlight, month/year navigation, Tamrielic date `14th of Evening
Star, 4E 201`, `FIRST QUARTER` moon icon) and control center (home 430x478,
Wi-Fi/Bluetooth subviews 430x522; live volume/mic/brightness sliders and mute toggles, battery state, Wi-Fi and
Bluetooth rows, Wi-Fi scan/list/inline PSK/connect/error handling, Bluetooth
power/scan/device list/pair/connect/disconnect). Added `setControlView(view)`
and `calendarShift(delta)` to the `skyrim` IPC target. Fixed `StoneFrame.qml`
to use a valid 9-slice `Image.sourceClipRect` implementation with transparent
outer margin and inset panel fill (31px). Verified repo launch, IPC switching
and close, live values against `wpctl`/`brightnessctl`/`nmcli`/`bluetoothctl`,
and restored volume 0.76, source 1.00, brightness 100%; only the known Qt
6.12.0/6.12.1 package-build warning appears in the log. Screenshots:
`out/qs-phase3-calendar.png`, `out/qs-phase3-control-center.png`,
`out/qs-phase3-control-center-wifi.png`,
`out/qs-phase3-control-center-bluetooth.png`.

### Phase 4 - Atlas of Holds [x]

Deliver:

- `Panels/AtlasPanel.qml`: large centered framed layer surface (transparent
  outside the carved stone frame; the dimmed/blurred current scene lives only
  inside the frame), left rail of eight holds with sigil/roman/name, animated
  hero preview crossfade, hold motto, fit mode (`cover`/`contain`/`tile` as
  supported by hyprpaper), live fit/crop preview, preview cache generated via
  existing ffmpeg approach if needed, and custom image browse via `zenity`
  (`FileDialog` or zenity is available) copied into
  `~/.config/skyrim-rice/wallpapers/custom/`. A full-screen transparent input
  surface may sit behind the frame for click-outside/keyboard capture, but it
  must not paint outside the frame.
- Assignment writes runtime hold map/overrides the same way `hold.py` does,
  applies the wallpaper through hyprpaper IPC, and keeps the eight-hold rail.
  Keyboard: arrows/1-8 select, `F` fit, `B` browse,
  `Enter` assign, `Esc` close; mouse click works.
- Bind `SUPER+Shift+W` to Quickshell Atlas (via IPC or a wrapper) and keep
  the live session's current hold state restored after testing.
- Test: open via IPC, screenshot, select a different hold with IPC/keyboard,
  assign and confirm `hyprctl hyprpaper listactive`/hold state changes, then
  restore the original hold/wallpaper.

Screenshot: `out/qs-phase4-atlas.png`.

Result (2026-12-15): Implemented `Panels/AtlasPanel.qml` inside the shared transparent `PanelOverlay` with a centered 1640x900 carved-stone frame; the dimmed/blurred scene fills only the 31px frame interior and the desktop remains visible outside it. Added the header/compass (N/E/S/W, 8 ticks, gold direction needle), eight-hold rail with cached thumbnails, 16:9 crossfaded hero, motto/meta/custom-override line, fit cycle (`cover`/`contain`/`tile`), zenity custom browse with safe copy/override persistence, keyboard/click handling, and async ffmpeg preview generation under `Paths.cacheRoot + "/atlas"` with source-wallpaper fallback while pending. `Holds` now persists workspace hold choices to `$CONFIG/hypr/holds.json`, `$STORE/holds.json`, runtime `skyrim-hold`, clears overrides, updates the in-memory model for the bar, and applies via `hyprctl hyprpaper wallpaper` with hyprpaper recovery/retries; `shell.qml` adds `atlasSelect`/`atlasCycleFit`/`atlasApply`/`atlasBrowse`/`atlasClose` IPC wired through `ShellState`. `SUPER+SHIFT+W` now calls `qs ipc call skyrim openPanel atlas`. Verified repo launch (only the known Qt 6.12.0/6.12.1 WARN, no QML errors), opening via IPC, `atlasSelect 4` + `atlasCycleFit` (Windhelm, SOUTH, volcanic hero, CONTAIN), and `atlasApply` on workspace 1 (`listactive` -> `themes/realistic/assets/wallpapers/volcanic.png`, live/store hold maps and runtime state -> `1|WINDHELM|volcanic`, bar wordmark -> `◆ WINDHELM`). Restored backups and original tundra wallpaper/workspace, confirmed repo `assets/holds.json` unchanged, stopped Quickshell, and restored waybar/swaync. Screenshots: `out/qs-phase4-atlas.png`, `out/qs-phase4-atlas-selected.png`, `out/qs-phase4-atlas-applied.png`.

### Phase 5 - Journal overlay [x]

Deliver:

- `Panels/JournalPanel.qml` using the `journal.png` plate / carved-stone
  journal aesthetic, with search and keyboard navigation, modes:
  - `drun`: applications from `DesktopEntries` or `.desktop` parsing; search
    and launch.
  - `windows`: Hyprland clients/toplevels; filter and focus.
  - `shouts`: lock via Quickshell IPC, suspend, logout, reboot; do not trigger
    destructive test actions.
  - `keys`: live `hyprctl binds -j` cheatsheet matching `scripts/keys.sh`;
    read-only; Enter/Esc closes.
  - `clipboard`: `cliphist list` history; Enter decodes to `wl-copy`.
- `ShellState.openJournal(mode)` opens the requested mode; Esc
  closes; outside click closes. Update `SUPER+R`, `SUPER+Tab`,
  `SUPER+Shift+R`, `SUPER+Shift+K`, `SUPER+Shift+V` bindings to Quickshell
  IPC. Keep temporary legacy configs until phase 7.
- Test: open each mode via IPC and screenshot at least launcher and keys;
  filter list, move selection, close without errors. Do not execute logout,
  reboot, or suspend actions; do not clobber the user's clipboard history.

Screenshots: `out/qs-phase5-launcher.png`, `out/qs-phase5-keys.png`.

Result (2026-12-15): Implemented `Panels/JournalPanel.qml` as a centered 842x652 carved-stone surface (31px `StoneFrame` around the opaque 780x590 `assets/chrome/journal.png` plate; desktop remains visible outside the frame) inside the shared transparent `PanelOverlay` with exclusive keyboard focus, Esc/outside-click close, Tab/Shift+Tab mode cycling, clickable tabs/rows, wheel navigation and all five modes: filtered `DesktopEntries` drun (terminal apps via `terminal.sh`), `hyprctl -j clients` focus via `hl.dsp.focus({ window = "address:…" })`, shouts (Quickshell lock IPC/suspend/exit/reboot, not activated in tests), live `keys.sh` two-column cheatsheet, and `cliphist list`/numeric-ID `cliphist decode | wl-copy` clipboard history. Added `journalQuery`/`journalMove`/`journalActivate`/`journalState` IPC plus journal fields in `getState`, wired through `ShellState`; updated the five Hyprland journal bindings to Quickshell IPC. Verified repo launch (only the known Qt 6.12.0/6.12.1 WARN), 93 drun apps / Dolphin filter, 60 key rows / wallpaper filter, real window focus switch to a temporary zenity window (then closed and original focus restored), terminal launch (htop opened and closed), clipboard 750 entries and empty-filter state without overwriting clipboard, and shouts without activation; wtype/ydotool/xdotool are not installed, so keyboard/mouse handlers were verified structurally plus IPC state transitions. Screenshots: `out/qs-phase5-launcher.png`, `out/qs-phase5-launcher-filtered.png`, `out/qs-phase5-keys.png`, `out/qs-phase5-windows.png`, `out/qs-phase5-clipboard.png`, `out/qs-phase5-clipboard-empty.png`, `out/qs-phase5-clipboard-scrolled.png`, `out/qs-phase5-shouts.png`.

### Phase 6 - Lock screen [x]

Deliver:

- `Lock/LockView.qml` + `Lock/LockController.qml` with
  `Quickshell.Wayland.WlSessionLock`: frame loop from installed `lockframes`
  with 0.5s crossfade (fallback to the theme color/background if frames are
  missing), Cinzel clock, Tamrielic date, active hold label, stone password
  channel, inline auth states, caps-lock cue, no unlock IPC.
- PAM authentication matching the existing system PAM service (the service
  name is `hyprlock`); verify the service name and `PamContext` API from local
  qmltypes before coding.
- Preview mode (environment variable or explicit preview component) that
  renders the exact LockView in a full-screen overlay for safe screenshot
  without locking the live session. If feasible, test the actual
  `WlSessionLock` in a nested Hyprland and capture a screenshot there; never
  leave the user's live session locked.
- Replace hyprlock triggers in `themes/realistic/.config/hypr/hyprland.lua`
  and `hypridle.conf` with Quickshell lock IPC/commands; retain a documented
  fallback only if live lock recovery cannot be verified.

Screenshot: `out/qs-phase6-lock.png`.

Result (2026-12-15): Implemented shared `Lock/LockController.qml` and
`Lock/LockView.qml` (1 fps/0.5 s frame crossfade, active hold composite →
wordwall → night fallback, Cinzel clock, hold label, Tamrielic date, stone
channel, inline PAM/caps states, system PAM service `hyprlock`, PAM-only
unlock, no unlock IPC), safe `SKYRIM_LOCK_PREVIEW=1` overlay (`Lock/LockPreview.qml`),
`WlSessionLock` in `shell.qml`, IPC `lock()`/`getState.locked`, and trigger
migration in `hyprland.lua`, `hypridle.conf`, `JournalPanel.qml`, and
`scripts/recover-lock.sh`. Verified normal launch, preview and no-frames
fallback screenshots, PAM failure path (completed Error; no QML errors), and
a real nested Hyprland `WlSessionLock` unlock-free test; successful PAM
authentication requires the user password.

### Phase 7 - Cutover, cleanup, documentation [x]

Deliver:

- Final autostart/bindings/installer cutover: Quickshell starts as the default
  shell; obsolete Waybar, swaync, rofi launcher, GTK calendar/control center,
  and wallpicker files/scripts/configs removed from repo and installer once
  no references remain. Keep scripts still used by Quickshell or SDDM.
- Fix `hypridle.conf` `hold.py` path if it still points at `waybar/scripts`.
- Update `README.md`, `SPEC.md`, this document's checkboxes/results, and
  package hints for the Quickshell surfaces. Refresh final screenshots.
- Cleanup verification: temp-HOME `./install.sh` smoke test, QML launch from
  both repo and installed-style path, no QML errors, IPC smoke, final
  screenshots, `git diff --check`. Do not commit; main commits after review.

Screenshots: `out/quickshell-desktop.png`, `quickshell-media.png`,
`quickshell-journal.png`, `quickshell-keys.png`, `quickshell-atlas.png`,
`quickshell-control-center.png`, `quickshell-calendar.png`,
`quickshell-lock.png`.

Result (2026-12-15): Restored persistent Roman workspace numerals I-VIII in
the Quickshell bar (`Bar/Compass.qml`) with active gold numeral/marker, hover
hold-name label, click activation, and cells sized to fit `VIII` without
clipping/overlap; kept Atlas rail/meta, journal window labels, keybind
descriptions, and docs in Roman I-VIII. Moved still-used art into `assets/chrome/`
(`stone-edge*.png`, `journal.png`, `stone-rule.png`) and `assets/icons/`
(tray icons), updated all QML through `Paths.asset(...)`, and removed the
legacy `Paths` waybar helpers. Deleted the legacy config directories
(`waybar`, `swaync`, `rofi`, `control-center`, `connect-dialog`) and
`hypr/hyprlock.conf`; deleted the obsolete Python/rofi/GTK/OSD/lock-frame
helpers and trimmed `clipboard.sh` to watch/store/clear. `make_lock_frames.sh`
stays for installer lockframe generation. Updated `hyprland.lua` hold path,
removed stale GTK/rofi rules, and wired media/brightness keys to inline
`wpctl`/`brightnessctl` + `qs ipc call skyrim showOsd`; fixed `hypridle.conf`
hold paths while keeping Quickshell lock + documented emergency hyprlock
fallback. Installer now copies only Quickshell-era config dirs, removes old
configs/scripts, installs only runtime helpers, and updates dependency hints
and Done IPC/controls text. Rewrote README/SPEC, refreshed PROMPTS/test docs,
and cleaned QUICKSHELL architecture/risk notes. Verified repo and temp-HOME
installed-style Quickshell launches with only the known Qt warning, IPC
state/panels/journal/OSD transitions, framed-panel transparency, clean
1920x1080 screenshots, temp-HOME install smoke with stubbed sudo/hyprctl,
syntax checks, and legacy-reference audit.

## 5. Verification commands

```sh
# Launch from repo config (never daemonize during tests)
quickshell -p themes/realistic/.config/quickshell >out/qs-test.log 2>&1 &
QS_PID=$!
sleep 2
qs ipc -p themes/realistic/.config/quickshell show
grim out/qs-test.png
kill "$QS_PID"

# Installed-style path check (after install.sh in temp HOME if needed)
HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/home/.config" quickshell >out/qs-installed.log 2>&1 &

# Syntax/static checks
python3 -m py_compile scripts/*.py
bash -n install.sh scripts/*.sh
luac -p themes/realistic/.config/hypr/hyprland.lua
git diff --check
```

The live session now runs Quickshell (plus `hyprpaper`/`hypridle`). During
pre-cutover phases tests stopped/restored the then-active bar/notification
daemons; never leave the desktop without a bar while testing, and do not run a
second notification daemon alongside Quickshell.

## 6. Known risks

- Quickshell 0.3.2 warns it was built for Qt 6.12.0 against system Qt 6.12.1;
  any crash is a blocker to report and work around, not hide.
- Layer-shell surfaces do not receive `imgborders`; Quickshell paints stone
  frames itself with `StoneFrame` (9-slice `Image.sourceClipRect`) and
  `assets/chrome/grand-frame.png`.
- Notification daemon ownership is exclusive; never run a second notification
  daemon alongside Quickshell's notification server.
- Wi-Fi PSK focus/IME, Bluetooth pairing, and clipboard ownership are the
  likely input edge cases.
- `WlSessionLock` failure can strand a session; test preview and nested
  sessions first, and keep PAM/lock recovery conservative.
- Keep the palette and hold map single-sourced (`Theme.qml`, `Holds.qml`) so
  phases do not diverge visually or functionally.
