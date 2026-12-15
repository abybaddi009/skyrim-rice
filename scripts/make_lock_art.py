#!/usr/bin/env python3
"""Generate the word-wall lock art.

One composite per hold: the current scene, blurred and dimmed, with a
transparent central window and a band of engraved stone, Elder Futhark
strokes (public domain), frost, and a bronze underlight. hold.py links the
matching composite to lock-<scene>.png; the Quickshell lock uses it as a
frame-less fallback.

Usage:
    python3 scripts/make_lock_art.py
"""
from __future__ import annotations

import json
import random
import subprocess
from pathlib import Path

from PIL import Image, ImageEnhance, ImageFilter

W, H = 2560, 1440
ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "themes" / "realistic" / "assets" / "lock"
SEED = 20261210

# Elder Futhark, reduced to stroke sets in a 1x1 box. Public domain.
RUNES: tuple[tuple[tuple[float, float, float, float], ...], ...] = (
    ((0.3, 0.0, 0.3, 1.0), (0.3, 0.0, 0.8, 0.28), (0.3, 0.4, 0.7, 0.6)),          # fehu
    ((0.25, 0.0, 0.25, 1.0), (0.25, 0.0, 0.75, 0.28), (0.25, 0.36, 0.7, 0.55)),    # uruz
    ((0.3, 0.0, 0.3, 1.0), (0.3, 0.2, 0.78, 0.45), (0.3, 0.7, 0.78, 0.45)),        # thurisaz
    ((0.3, 0.0, 0.3, 1.0), (0.3, 0.0, 0.75, 0.3), (0.3, 0.45, 0.75, 0.75)),        # ansuz
    ((0.3, 0.0, 0.3, 1.0), (0.3, 0.0, 0.8, 0.3), (0.3, 0.25, 0.7, 0.0)),           # raidho
    ((0.3, 0.0, 0.7, 0.5), (0.7, 0.5, 0.3, 1.0)),                                   # kenaz
    ((0.25, 0.0, 0.75, 1.0), (0.75, 0.0, 0.25, 1.0)),                               # gebo
    ((0.3, 0.0, 0.3, 1.0), (0.3, 0.0, 0.7, 0.3), (0.7, 0.3, 0.3, 0.55)),           # wunjo
    ((0.25, 0.0, 0.25, 1.0), (0.75, 0.0, 0.75, 1.0), (0.25, 0.5, 0.75, 0.5)),      # hagalaz
    ((0.3, 0.0, 0.3, 1.0), (0.3, 0.25, 0.75, 0.45)),                                # naudiz
    ((0.3, 0.0, 0.3, 1.0),),                                                         # isa
    ((0.25, 0.25, 0.72, 0.0), (0.72, 0.0, 0.72, 0.75), (0.25, 0.5, 0.72, 1.0)),    # jera
    ((0.3, 0.0, 0.3, 1.0), (0.3, 0.35, 0.7, 0.65), (0.7, 0.65, 0.7, 1.0)),         # eihwaz
    ((0.2, 0.0, 0.2, 1.0), (0.55, 0.0, 0.55, 1.0), (0.2, 0.0, 0.75, 0.3),
     (0.75, 0.3, 0.2, 0.6)),                                                        # perthro
    ((0.3, 0.0, 0.3, 1.0), (0.3, 0.0, 0.78, 0.35), (0.3, 0.4, 0.78, 0.05)),         # algiz
    ((0.25, 0.3, 0.7, 0.0), (0.7, 0.0, 0.7, 0.65), (0.7, 0.65, 0.25, 1.0)),         # sowilo
    ((0.3, 0.0, 0.3, 1.0), (0.3, 0.0, 0.75, 0.5), (0.3, 1.0, 0.75, 0.5)),           # tiwaz
    ((0.3, 0.0, 0.3, 1.0), (0.3, 0.0, 0.7, 0.3), (0.7, 0.3, 0.3, 0.6),
     (0.3, 0.6, 0.7, 1.0)),                                                          # berkanaz
    ((0.3, 0.0, 0.3, 1.0), (0.3, 0.0, 0.7, 0.2), (0.7, 0.2, 0.7, 0.8),
     (0.7, 0.8, 0.3, 1.0)),                                                          # ehwaz
    ((0.3, 0.0, 0.3, 1.0), (0.3, 0.0, 0.7, 0.3), (0.7, 0.3, 0.3, 0.6),
     (0.3, 0.6, 0.7, 1.0)),                                                          # mannaz
    ((0.3, 0.0, 0.3, 1.0), (0.3, 1.0, 0.7, 0.7)),                                   # laguz
    ((0.25, 0.0, 0.25, 1.0), (0.75, 0.0, 0.75, 1.0), (0.25, 0.0, 0.75, 0.5)),      # ingwaz
    ((0.25, 0.0, 0.75, 1.0), (0.75, 0.0, 0.25, 1.0)),                               # dagaz
    ((0.45, 0.0, 0.45, 0.6), (0.45, 0.6, 0.2, 1.0), (0.45, 0.6, 0.75, 1.0)),       # othala
)


def path_for_rune(rune: tuple[tuple[float, float, float, float], ...],
                  x: float, y: float, s: float) -> str:
    d: list[str] = []
    for x1, y1, x2, y2 in rune:
        d.append(f"M {x + x1 * s:.1f},{y + y1 * s:.1f} L {x + x2 * s:.1f},{y + y2 * s:.1f}")
    return " ".join(d)


def build_svg() -> str:
    rng = random.Random(SEED)
    parts: list[str] = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" '
        f'viewBox="0 0 {W} {H}">',
        "<defs>",
        '<linearGradient id="underlight" x1="0" y1="0" x2="0" y2="1">'
        '<stop offset="0" stop-color="#b8975a" stop-opacity="0"/>'
        '<stop offset="0.65" stop-color="#b8975a" stop-opacity="0.08"/>'
        '<stop offset="1" stop-color="#d98e5c" stop-opacity="0.34"/>'
        '</linearGradient>',
        '<linearGradient id="frost" x1="0" y1="0" x2="0" y2="1">'
        '<stop offset="0" stop-color="#e6dccb" stop-opacity="0.5"/>'
        '<stop offset="1" stop-color="#e6dccb" stop-opacity="0"/>'
        '</linearGradient>',
        f'<mask id="window" maskUnits="userSpaceOnUse" x="0" y="0" width="{W}" height="{H}">'
        f'<rect width="{W}" height="{H}" fill="#fff"/>'
        # 60% wide central arch, clear from the top band down to the stone sill.
        '<path d="M 512 1040 L 512 620 Q 512 300 1280 300 '
        'Q 2048 300 2048 620 L 2048 1040 Z" fill="#000"/>'
        '</mask>',
        "</defs>",
    ]

    # Stone courses. The wall is intentionally wide and cropped by the screen.
    parts.append('<g mask="url(#window)">')
    left, right = 120, W - 120
    top, bottom = 240, H
    y = top
    row = 0
    while y < bottom:
        row_h = rng.randint(64, 96)
        x = left - rng.randint(0, 100)
        while x < right:
            w = rng.randint(150, 310)
            chipped = rng.random() < 0.12
            dx = rng.randint(-14, 14) if chipped else 0
            dy = rng.randint(-10, 10) if chipped else 0
            parts.append(
                f'<rect x="{x + dx}" y="{y + dy}" width="{w}" height="{row_h - 4}" '
                f'rx="0" fill="#0b171e" opacity="{rng.uniform(0.34, 0.68):.2f}"/>'
            )
            # Engraved runes in a subset of stones.
            if rng.random() < 0.55:
                rune = RUNES[rng.randrange(len(RUNES))]
                scale = rng.uniform(24, 44)
                rx = x + 32 + rng.uniform(0, max(1, w - scale - 64))
                ry = y + 14 + (row_h - scale) * 0.35
                d = path_for_rune(rune, rx, ry, scale)
                parts.append(
                    f'<path d="{d}" stroke="#b8975a" stroke-width="{max(3, scale / 9):.1f}" '
                    f'fill="none" opacity="{rng.uniform(0.24, 0.58):.2f}"/>'
                )
            x += w
        y += row_h
        row += 1

    # Deep cracks and frost veins.
    for _ in range(24):
        x = rng.choice((rng.uniform(0, 260), rng.uniform(W - 260, W)))
        y = rng.uniform(0, H)
        d = f"M {x:.0f},{y:.0f}"
        for _ in range(rng.randint(3, 7)):
            x += rng.uniform(-26, 26)
            y += rng.uniform(24, 70)
            d += f" L {x:.0f},{y:.0f}"
        parts.append(f'<path d="{d}" stroke="#e6dccb" stroke-width="{rng.choice((1, 2, 2, 3))}" '
                     f'fill="none" opacity="{rng.uniform(0.08, 0.28):.2f}"/>')

    # Frost accumulation at the extreme edges.
    parts.append("</g>")
    for _ in range(260):
        edge = rng.choice(("top", "bottom", "left", "right"))
        if edge == "top":
            x, y = rng.uniform(0, W), rng.uniform(0, 110)
        elif edge == "bottom":
            x, y = rng.uniform(0, W), rng.uniform(H - 120, H)
        elif edge == "left":
            x, y = rng.uniform(0, 100), rng.uniform(0, H)
        else:
            x, y = rng.uniform(W - 100, W), rng.uniform(0, H)
        parts.append(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{rng.uniform(1, 6):.1f}" '
                     f'fill="#e6dccb" opacity="{rng.uniform(0.04, 0.22):.2f}"/>')

    parts.append(f'<g mask="url(#window)"><rect x="0" y="{top}" width="{W}" height="{bottom - top}" fill="url(#underlight)"/></g>')
    parts.append("</svg>")
    return "\n".join(parts) + "\n"


UI = ROOT / "themes" / "realistic" / "assets" / "ui"
CONSTELLATIONS = ("constellation-mage.png", "constellation-warrior.png", "constellation-thief.png")


def _overlay(base: Image.Image, name: str, size: int, xy: tuple[int, int], opacity: float) -> None:
    path = UI / name
    if not path.is_file():
        return
    art = Image.open(path).convert("RGBA")
    art.thumbnail((size, size), Image.Resampling.LANCZOS)
    if opacity < 1:
        art.putalpha(art.getchannel("A").point(lambda v: int(v * opacity)))
    base.alpha_composite(art, xy)


def decorate(base: Image.Image, hold_id: int) -> None:
    """Etch the hold sigil, a faint constellation, and corner tracery into the scene."""
    _overlay(base, CONSTELLATIONS[(hold_id - 1) % len(CONSTELLATIONS)], 900, ((W - 900) // 2, 330), 0.16)
    _overlay(base, f"hold-{hold_id}.png", 300, ((W - 300) // 2, 1050), 0.45)
    _overlay(base, "filigree-sw.png", 300, (60, H - 360), 0.32)
    _overlay(base, "filigree-se.png", 300, (W - 360, H - 360), 0.32)


def build_composite(wordwall: Path, wallpaper: Path, out: Path, hold_id: int) -> None:
    """Bake the blurred scene under the alpha word wall.

    the lock renders the full frame at any resolution, so a single image is
    cannot cover both 1440p and 720p outputs. A precomposited background is
    resolution-independent: it is fitted to the monitor automatically.
    """
    scene = Image.open(wallpaper).convert("RGB")
    scene = scene.resize((W, H), Image.Resampling.LANCZOS)
    scene = scene.filter(ImageFilter.GaussianBlur(22))
    scene = ImageEnhance.Brightness(scene).enhance(0.34)
    wall = Image.open(wordwall).convert("RGBA")
    base = scene.convert("RGBA")
    base.alpha_composite(wall)
    decorate(base, hold_id)
    out.parent.mkdir(parents=True, exist_ok=True)
    base.convert("RGB").save(out, optimize=True)
    print(f"wrote {out.relative_to(ROOT)}")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    svg = OUT / "wordwall.svg"
    png = OUT / "wordwall.png"
    svg.write_text(build_svg())
    subprocess.run(["rsvg-convert", "-w", str(W), "-h", str(H), "-o", str(png), str(svg)], check=True)
    print(f"wrote {png.relative_to(ROOT)}")
    holds = json.loads((ROOT / "assets" / "holds.json").read_text())
    for hold in holds:
        wallpaper = ROOT / "themes" / "realistic" / "assets" / "wallpapers" / f"{hold['scene']}.png"
        build_composite(png, wallpaper, OUT / f"lock-{hold['scene']}.png", hold["id"])


if __name__ == "__main__":
    main()
