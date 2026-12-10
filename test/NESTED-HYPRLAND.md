# Nested Hyprland for screenshots

Run a real Hyprland session inside the current Wayland desktop. No TTY
switch, no logind seat takeover, no locking the host KDE session.

Verified on this machine: Hyprland 0.57.2, Aquamarine 0.16, KDE Wayland
host, 2026-12-10. The nested output was 1280x720; scale is forced to 1 so
760px-wide rofi themes fit.

## Why the obvious commands fail

| Attempt | Result |
|---|---|
| `Hyprland` directly from a terminal | Tries to take the DRM session; this is the TTY route. |
| `WLR_BACKENDS=headless`, `AQ_HEADLESS=1` | `CBackend::create() failed!`; Hyprland crashes. |
| Private `XDG_RUNTIME_DIR` without a host socket | Aquamarine sees no Wayland display. |
| Hyprland without a TTY | It refuses / behaves differently. Use `script`. |
| Giant rofi over a 1280x720 output | Host scale 2 produces a 640x360 logical screen. Force scale 1. |

## Working recipe: bare-metal nested session

`start-hyprland` is the watchdog wrapper. Using it removes the red
"Hyprland was started without start-hyprland" overlay, which otherwise
contaminates screenshots. If the wrapper is unavailable, the direct
`Hyprland` command still works but leaves that overlay.

Save this as `test/nested-session.sh` or run the block directly. It starts a
nested session, waits for IPC, and leaves the session running for screenshots
or interaction.

```bash
#!/usr/bin/env bash
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
THEME="${1:-pixel}"
HOST_RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
HOST_DISPLAY="${WAYLAND_DISPLAY:-}"

if [ -z "$HOST_DISPLAY" ]; then
    echo "not in a Wayland session: WAYLAND_DISPLAY is unset" >&2
    exit 1
fi

BASE=/tmp/hypr-nested
rm -rf "$BASE" "$BASE-home"
mkdir -p "$BASE" "$BASE-home/.config"
chmod 700 "$BASE"

# Aquamarine's Wayland backend connects through this symlink.
# Hyprland replaces it with its own server socket once it owns the name.
ln -s "$HOST_RUNTIME/$HOST_DISPLAY" "$BASE/$HOST_DISPLAY"

export XDG_RUNTIME_DIR="$BASE"
export HOME="$BASE-home"
export XDG_CONFIG_HOME="$HOME/.config"
export WAYLAND_DISPLAY="$HOST_DISPLAY"
export XDG_CURRENT_DESKTOP=Hyprland
export XDG_SESSION_TYPE=wayland
export AQ_BACKEND=wayland

# Native Wayland clients only. X11 clients would look at the host display.
unset DISPLAY XAUTHORITY

cp -a "$REPO/themes/$THEME/.config/." "$XDG_CONFIG_HOME/"

# The bundled pixel fonts must be visible to fontconfig in the private HOME.
mkdir -p "$HOME/.local/share/fonts"
cp "$REPO/assets/fonts/"*.ttf "$HOME/.local/share/fonts/"
fc-cache -f "$HOME/.local/share/fonts" >/dev/null

# A pty is required. start-hyprland passes everything after -- to Hyprland.
# Do not use --i-am-really-stupid unless actually running as root.
script -qefc "start-hyprland -- -c '$XDG_CONFIG_HOME/hypr/hyprland.lua'" \
    /tmp/hypr-nested.log >/dev/null 2>&1 &
launcher=$!

# Wait for the IPC socket; do not sleep blindly.
for _ in $(seq 1 40); do
    if ls "$XDG_RUNTIME_DIR"/hypr/*/.socket.sock >/dev/null 2>&1; then
        break
    fi
    if ! kill -0 "$launcher" 2>/dev/null; then
        echo "nested compositor died; tail of log:" >&2
        tail -40 /tmp/hypr-nested.log >&2
        exit 1
    fi
    sleep 0.25
done

sig=$(basename "$(dirname "$(ls "$XDG_RUNTIME_DIR"/hypr/*/.socket.sock | head -1)")")
out=$(hyprctl -j monitors | python3 -c 'import json,sys; print(json.load(sys.stdin)[0]["name"])')

# Host scale 2 would make the logical screen 640x360. Force 1.
# Hyprland 0.57 has no `monitor` keyword; use the Lua API.
hyprctl eval "hl.monitor({ output = \"$out\", mode = \"1280x720@60\", position = \"auto\", scale = 1 })" >/dev/null 2>&1 || true

printf 'nested Hyprland ready\n'
printf '  HYPRLAND_INSTANCE_SIGNATURE=%s\n' "$sig"
printf '  output=%s\n' "$out"
printf '  nested WAYLAND_DISPLAY=%s\n' "$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'wayland-*' -printf '%f\n' | head -1)"
```

`start-hyprland` must run under a TTY. `script -qefc` supplies one without
leaving the current session. Do not omit it.

### Screenshot inside the nested session

Read the signature and socket from the output, then:

```bash
export HYPRLAND_INSTANCE_SIGNATURE='<signature>'
export XDG_RUNTIME_DIR=/tmp/hypr-nested
export WAYLAND_DISPLAY='<nested wayland socket>'

# Open something native, e.g. waybar is already autostarted by the config.
grim -o "$(hyprctl -j monitors | python3 -c 'import json,sys; print(json.load(sys.stdin)[0]["name"])')" \
     /tmp/nested-desktop.png
```

To capture a client, launch it with the same `WAYLAND_DISPLAY` and an unset
`DISPLAY`. For example:

```bash
unset DISPLAY XAUTHORITY
WAYLAND_DISPLAY="$nested" waybar >/tmp/waybar.log 2>&1 &
WAYLAND_DISPLAY="$nested" wezterm start >/tmp/wezterm.log 2>&1 &
sleep 2
WAYLAND_DISPLAY="$nested" grim -o "$out" /tmp/nested-window.png
```

Stop the nested compositor with Hyprland IPC:

```bash
HYPRLAND_INSTANCE_SIGNATURE="$sig" XDG_RUNTIME_DIR=/tmp/hypr-nested \
    hyprctl dispatch exit
```

Never `pkill -f Hyprland`: that can match the host session.

## Container path

`test/run-container.sh` is the isolated alternative:

```bash
./test/run-container.sh pixel
```

It builds an Arch image on first use, mounts the host Wayland socket at
`/tmp/xdg/wayland-0`, and runs Hyprland with a fresh container HOME. It is
interactive; it does not automate screenshots. Use it when you want the
packaged Arch stack, or when the bare host stack lacks a Wayland build of
a client. The container's Hyprland also gives Xwayland, which the bare
Wayland-backend nesting does not reliably provide.

## Rofi caveat

The bare nested session deliberately unsets `DISPLAY`, so rofi must be a
Wayland build. An X11-only rofi can start and even stay alive without mapping
a surface. Check before blaming the theme:

```bash
ldd "$(command -v rofi)" | grep -i wayland
rofi -help | grep -i wayland
```

If neither matches, use `rofi-wayland`, or capture rofi from the container
path where Xwayland is available. Do not run nested Hyprland with the host's
`DISPLAY` set just to make rofi appear: the window then belongs to the host
session, not the nested screenshot.

## Traps summary

- Use Aquamarine's Wayland backend: `AQ_BACKEND=wayland`.
- Use a private `XDG_RUNTIME_DIR` with a symlink to the host socket.
- Use `start-hyprland` to avoid the start warning overlay.
- Use `script -qefc` to provide the required pty.
- Force monitor scale 1 after startup.
- Unset `DISPLAY` and `XAUTHORITY` for native clients.
- Set `XDG_CURRENT_DESKTOP=Hyprland`, or Hyprland warns that KDE manages it.
- Shut down through `hyprctl dispatch exit`, not a broad `pkill`.
