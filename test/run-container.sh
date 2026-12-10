#!/usr/bin/env bash
# Run one rice theme as a nested Hyprland window in a rootless Arch container.
# Nothing on the host is modified; the image only needs podman once.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="${SKYRIM_IMAGE:-localhost/skyrim-rice-test}"
SOCK="${WAYLAND_DISPLAY:-wayland-1}"
RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
MOD="${SKYRIM_MOD:-SUPER}"
THEME="${1:-${SKYRIM_THEME:-realistic}}"

case "$THEME" in
    realistic|pixel) ;;
    *) echo "theme must be realistic or pixel" >&2; exit 2 ;;
esac

if [ -z "${WAYLAND_DISPLAY:-}" ]; then
    echo "not in a Wayland session; set WAYLAND_DISPLAY or log into one" >&2
    exit 1
fi

if ! podman image exists "$IMAGE"; then
    echo "==> building $IMAGE (first run, needs network)"
    podman build -t "$IMAGE" "$ROOT/test"
fi

DRI=()
[ -d /dev/dri ] && DRI=(--device /dev/dri)

exec podman run --rm -it \
    "${DRI[@]}" \
    -v "$RUNTIME/$SOCK:/tmp/xdg/wayland-0:rw" \
    -v "$RUNTIME/$SOCK.lock:/tmp/xdg/wayland-0.lock:rw" \
    -v "$ROOT:/rice:ro" \
    -e XDG_RUNTIME_DIR=/tmp/xdg \
    -e WAYLAND_DISPLAY=wayland-0 \
    -e SKYRIM_MOD="$MOD" \
    -e SKYRIM_THEME="$THEME" \
    "$IMAGE" bash -c '
        printf "0123456789abcdef0123456789abcdef\n" > /etc/machine-id
        chmod 700 /tmp/xdg
        bash /rice/install.sh "$SKYRIM_THEME" >/tmp/install.log 2>&1 || { cat /tmp/install.log; exit 1; }
        printf "\nhl.monitor({ output = \"WAYLAND-1\", scale = 1 })\n" >> "$HOME/.config/hypr/hyprland.lua"
        case "$SKYRIM_MOD" in
            SUPER) ;;
            ALT|CTRL) sed -i "s/\"SUPER\"/\"$SKYRIM_MOD\"/" "$HOME/.config/hypr/hyprland.lua" ;;
            *) echo "SKYRIM_MOD must be SUPER, ALT or CTRL" >&2; exit 1 ;;
        esac
        echo "==> nested $SKYRIM_THEME theme: $SKYRIM_MOD+Return wezterm | $SKYRIM_MOD+R rofi | $SKYRIM_MOD+Shift+T switch | $SKYRIM_MOD+M exit"
        exec dbus-run-session -- Hyprland --i-am-really-stupid
    '
