#!/usr/bin/env python3
"""Keep the current hold and its wallpaper in sync.

Called by Hyprland on workspace changes, by the bar for its label, and by
hyprlock for the hold name. The scene map is assets/holds.json;
install.sh puts it at ~/.config/hypr/holds.json. A per-workspace custom
wallpaper in ~/.config/skyrim-rice/wallpaper-overrides.json takes precedence
over the hold's generated scene.

Usage:
    hold.py [workspace-id]
    hold.py --label
    hold.py --name
    hold.py --reapply
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
STATE_DIR = Path(os.environ.get("XDG_RUNTIME_DIR") or HOME / ".cache")
STATE = STATE_DIR / "skyrim-hold"
MAP_CANDIDATES = (
    CONFIG_HOME / "hypr" / "holds.json",
    Path(__file__).resolve().parent.parent / "assets" / "holds.json",
)
STORE = CONFIG_HOME / "skyrim-rice"
OVERRIDES = STORE / "wallpaper-overrides.json"


def load_map() -> dict[int, dict]:
    for path in MAP_CANDIDATES:
        if path.is_file():
            data = json.loads(path.read_text())
            return {int(item["id"]): item for item in data}
    return {}


def load_overrides() -> dict[int, Path]:
    try:
        data = json.loads(OVERRIDES.read_text())
    except (OSError, ValueError):
        return {}
    if not isinstance(data, dict):
        return {}
    overrides: dict[int, Path] = {}
    for key, value in data.items():
        if not isinstance(value, str):
            continue
        try:
            workspace = int(key)
        except (TypeError, ValueError):
            continue
        path = Path(value).expanduser()
        if path.is_file():
            overrides[workspace] = path
    return overrides


def active_workspace() -> int | None:
    try:
        result = subprocess.run(
            ["hyprctl", "activeworkspace", "-j"],
            capture_output=True, text=True, timeout=2, check=True,
        )
        return int(json.loads(result.stdout)["id"])
    except (OSError, subprocess.SubprocessError, ValueError, KeyError):
        return None


def read_state() -> dict | None:
    try:
        workspace, hold, scene = STATE.read_text().strip().split("|", 2)
        return {"id": int(workspace), "hold": hold, "scene": scene}
    except (OSError, ValueError):
        return None


def write_state(hold: dict) -> None:
    try:
        STATE_DIR.mkdir(parents=True, exist_ok=True)
        STATE.write_text(f"{hold['id']}|{hold['hold']}|{hold['scene']}")
    except OSError:
        pass


def apply(workspace: int | None, retry: bool = False) -> int:
    holds = load_map()
    if workspace is None:
        workspace = active_workspace()
    item = holds.get(workspace) if workspace is not None else None
    if item is None:
        return 1

    write_state(item)
    wallpaper = load_overrides().get(workspace)
    if wallpaper is None:
        wallpaper = CONFIG_HOME / "hypr" / "wallpapers" / f"{item['scene']}.png"
    attempts = 20 if retry else 1
    for _ in range(attempts):
        result = subprocess.run(
            ["hyprctl", "hyprpaper", "wallpaper", f",{wallpaper},cover"],
            capture_output=True, text=True,
        )
        if result.returncode == 0:
            return 0
        time.sleep(0.05)
    print(result.stderr.strip() or f"hyprpaper refused {wallpaper}", file=sys.stderr)
    return 1


def main() -> int:
    args = sys.argv[1:]
    holds = load_map()
    state = read_state()

    if "--label" in args:
        if state is None:
            workspace = active_workspace()
            state = holds.get(workspace) if workspace is not None else None
        if state is None:
            print("[—]")
        else:
            print(f"[{state['hold']}]")
        return 0

    if "--name" in args:
        if state is None:
            workspace = active_workspace()
            state = holds.get(workspace) if workspace is not None else None
        print(state["hold"] if state else "—")
        return 0

    if "--reapply" in args:
        return apply(active_workspace(), retry=True)

    if args:
        try:
            workspace = int(args[0])
        except ValueError:
            return 2
        return apply(workspace)

    return apply(active_workspace(), retry=True)


if __name__ == "__main__":
    raise SystemExit(main())
