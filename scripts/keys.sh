#!/usr/bin/env bash
# Print the live Hyprland keymap as a readable page (used by the journal).
# Selection is intentionally inert; the page is a reference, not an action.
set -u

if [ "$#" -gt 0 ]; then
    exit 0
fi

if ! command -v hyprctl >/dev/null 2>&1; then
    printf 'NO LIVE HYPRLAND SESSION\n'
    exit 0
fi

binds="$(hyprctl -j binds 2>/dev/null)" || {
    printf 'NO LIVE HYPRLAND SESSION\n'
    exit 0
}

BINDS="$binds" HOLDS="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/holds.json" \
python3 - <<'PY'
import json
import os
import sys

mod_names = {64: "SUPER", 8: "ALT", 4: "CTRL", 1: "SHIFT", 16: "MOD2",
             32: "MOD3", 128: "MOD5"}
key_names = {
    "Return": "RETURN", "left": "LEFT", "right": "RIGHT", "up": "UP",
    "down": "DOWN", "mouse_down": "SCROLL DOWN", "mouse_up": "SCROLL UP",
    "mouse:272": "LEFT MOUSE", "mouse:273": "RIGHT MOUSE",
    "PRINT": "PRINT", "slash": "/", "comma": ",", "period": ".",
}
exec_names = (
    ("env QT_QPA_PLATFORMTHEME=kde QT_QPA_PLATFORMTHEME_QT6=kde dolphin", "FILES / DOLPHIN"),
    ("wezterm start --always-new-process", "TERMINAL"),
    ("grim", "REGION SCREENSHOT"),
)
global_names = {
    "quickshell:journal-apps": "APPLICATIONS",
    "quickshell:journal-windows": "WINDOW SWITCHER",
    "quickshell:journal-shouts": "SHOUTS / SESSION",
    "quickshell:journal-keys": "KEYBIND CHEATSHEET",
    "quickshell:clipboard": "CLIPBOARD HISTORY",
    "quickshell:control-center": "CONTROL CENTER",
    "quickshell:calendar": "CALENDAR",
    "quickshell:atlas": "WALLPAPER ATLAS",
    "quickshell:lock": "LOCK SCREEN",
    "quickshell:toggle-caffeine": "TOGGLE KEEP AWAKE",
}
directions = {"left": "LEFT", "right": "RIGHT", "up": "UP", "down": "DOWN"}

hold_names = {}
try:
    with open(os.environ.get("HOLDS", ""), encoding="utf-8") as fh:
        for item in json.load(fh):
            hold_names[int(item["id"])] = item["hold"]
except (OSError, ValueError, KeyError, TypeError):
    pass


def mods(mask):
    return [name for bit, name in
            ((64, "SUPER"), (8, "ALT"), (4, "CTRL"), (1, "SHIFT"))
            if int(mask or 0) & bit]


def key_name(key):
    if key.startswith("XF86Audio"):
        return {
            "XF86AudioRaiseVolume": "VOL +",
            "XF86AudioLowerVolume": "VOL -",
            "XF86AudioMute": "MUTE",
            "XF86AudioMicMute": "MIC MUTE",
            "XF86AudioNext": "NEXT TRACK",
            "XF86AudioPrev": "PREV TRACK",
            "XF86AudioPlay": "PLAY",
            "XF86AudioPause": "PAUSE",
        }.get(key, key)
    return key_names.get(key, key.upper())


def hold_label(value):
    value = str(value).strip()
    if value.startswith("special:"):
        return "SCRATCHPAD"
    try:
        number = int(value)
    except ValueError:
        return value.upper()
    name = hold_names.get(number)
    return f"HOLD {number} · {name}" if name else f"HOLD {number}"


def describe(bind):
    description = bind.get("description") or bind.get("desc")
    if description:
        return str(description).upper()
    dispatcher = bind.get("dispatcher", "")
    arg = str(bind.get("arg", ""))
    key = bind.get("key", "")

    if dispatcher == "global" or dispatcher.endswith(".global"):
        return global_names.get(arg, arg.upper())

    if dispatcher == "exec":
        for prefix, label in exec_names:
            if arg == prefix or arg.endswith(prefix):
                return label
        media_commands = (
            ("wpctl set-volume", "RAISE / LOWER VOLUME"),
            ("wpctl set-mute @DEFAULT_AUDIO_SINK@", "MUTE AUDIO"),
            ("wpctl set-mute @DEFAULT_AUDIO_SOURCE@", "MUTE MICROPHONE"),
            ("playerctl play-pause", "PLAY / PAUSE"),
            ("playerctl next", "NEXT TRACK"),
            ("playerctl previous", "PREVIOUS TRACK"),
        )
        for prefix, label in media_commands:
            if arg.startswith(prefix):
                return label
        # Keep unknown commands useful, but on one compact page.
        command = arg.replace("$HOME", "~")
        return command if len(command) <= 54 else command[:51] + "..."

    if dispatcher in ("killactive", "closewindow"):
        return "CLOSE WINDOW"
    if dispatcher == "exit":
        return "EXIT HYPRLAND"
    if dispatcher == "fullscreen":
        return "TOGGLE FULLSCREEN"
    if dispatcher in ("togglefloating", "setfloating"):
        return "TOGGLE FLOAT"
    if dispatcher == "pseudo":
        return "TOGGLE PSEUDO"
    if dispatcher == "togglesplit":
        return "TOGGLE SPLIT"
    if dispatcher in ("movefocus", "focus"):
        direction = arg.split(":")[-1].split(",")[0]
        return f"FOCUS {directions.get(direction, direction.upper())}"
    if dispatcher in ("movewindow",):
        direction = arg.split(":")[-1].split(",")[0]
        if direction in directions:
            return f"MOVE WINDOW {directions[direction]}"
        return f"MOVE WINDOW TO {hold_label(direction)}"
    if dispatcher == "workspace":
        workspace = arg.split(":")[-1]
        if workspace in ("e+1", "e+2", "e+3"):
            return "NEXT HOLD"
        if workspace in ("e-1", "e-2", "e-3"):
            return "PREVIOUS HOLD"
        return hold_label(workspace)
    if dispatcher in ("movetoworkspace", "movetoworkspacesilent"):
        return f"SEND TO {hold_label(arg.split(':')[-1])}"
    if dispatcher == "togglespecialworkspace":
        return "TOGGLE SCRATCHPAD"
    if dispatcher == "resizeactive":
        return "RESIZE WINDOW"
    if dispatcher in ("dragwindow", "resizewindow"):
        return "DRAG / RESIZE WINDOW"

    # Media keys carry their meaning in the key itself.
    if key.startswith("XF86Audio"):
        return {
            "XF86AudioRaiseVolume": "RAISE VOLUME",
            "XF86AudioLowerVolume": "LOWER VOLUME",
            "XF86AudioMute": "MUTE AUDIO",
            "XF86AudioMicMute": "MUTE MICROPHONE",
            "XF86AudioNext": "NEXT TRACK",
            "XF86AudioPrev": "PREVIOUS TRACK",
            "XF86AudioPlay": "PLAY / PAUSE",
            "XF86AudioPause": "PLAY / PAUSE",
        }.get(key, "MEDIA KEY")

    if dispatcher:
        return f"{dispatcher.upper()} {arg}".strip()
    return "BINDING"


def row(bind):
    combo = " + ".join(mods(bind.get("modmask")) + [key_name(bind.get("key", ""))])
    return f"{combo:<24}  {describe(bind)}"


try:
    data = json.loads(os.environ.get("BINDS", ""))
except ValueError:
    print("COULD NOT READ THE HYPRLAND KEYMAP")
    sys.exit(0)

# Hyprland already reports config order; preserve it, but keep media keys last.
rows = []
for bind in data:
    if bind.get("submap"):
        continue
    rows.append((1 if bind.get("key", "").startswith("XF86") else 0, row(bind)))
for _, line in sorted(rows, key=lambda item: item[0]):
    print(line)
PY
