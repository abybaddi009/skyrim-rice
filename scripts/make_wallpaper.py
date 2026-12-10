#!/usr/bin/env python3
"""Generate the Skyrim rice wallpapers, one scene per hold.

The scenes are vector art: layered ridges, aurora, pines, standing stones and
a little weather. Everything is drawn here; no game assets are used. Each
scene uses a fixed seed, so a given scene is reproducible byte-for-byte in
its SVG form. PNG output is rasterised with rsvg-convert.

Usage:
    python3 scripts/make_wallpaper.py --all
    python3 scripts/make_wallpaper.py --scene tundra
"""
from __future__ import annotations

import argparse
import json
import math
import random
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

W, H = 2560, 1440
ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "themes" / "realistic" / "assets" / "wallpapers"
HOLDS = ROOT / "assets" / "holds.json"
SEED = 20261210


@dataclass(frozen=True)
class Scene:
    name: str
    sky: tuple[tuple[float, str], ...]
    stars: int
    aurora: tuple[str, str, str] | None
    moon: str | None
    moon_pos: tuple[int, int]
    moon_r: int
    secunda: str | None
    far: tuple[str, float, float]
    mid: tuple[str, float, float]
    near: tuple[str, float, float]
    snow: bool
    snow_color: str
    snow_line: int
    mist: str
    tree_color: str
    tree_density: int
    stone: bool
    stone_color: str
    rune_color: str
    water: tuple[str, str] | None
    accent: str
    overlay: str | None
    vignette: float
    haze: str


SCENES: dict[str, Scene] = {
    "tundra": Scene(
        name="tundra",
        sky=((0.0, "#091018"), (0.38, "#101f2d"), (0.68, "#173245"), (1.0, "#264a5e")),
        stars=180, aurora=("#6fd0b8", "#3d8f9c", "#9be8c8"),
        moon="#e6dccb", moon_pos=(2240, 180), moon_r=38,
        secunda="#c9c3ae",
        far=("#162630", 0.55, 0.055), mid=("#1a2c38", 0.0, 0.13),
        near=("#0e1b24", 0.35, 0.23),
        snow=True, snow_color="#e6dccb", snow_line=1180,
        mist="#16242e", tree_color="#0d1a22", tree_density=26,
        stone=True, stone_color="#0c151b", rune_color="#b8975a",
        water=None, accent="#b8975a", overlay=None,
        vignette=0.55, haze="#b8975a",
    ),
    "marsh": Scene(
        name="marsh",
        sky=((0.0, "#081411"), (0.36, "#102820"), (0.66, "#1d3d32"), (1.0, "#31584a")),
        stars=90, aurora=("#79c9a8", "#3c7d75", "#a4d8b4"),
        moon="#d7d6b8", moon_pos=(430, 220), moon_r=31,
        secunda=None,
        far=("#13261f", 0.0, 0.05), mid=("#183329", 0.0, 0.09),
        near=("#0a1814", 0.0, 0.11),
        snow=False, snow_color="#d7d6b8", snow_line=1200,
        mist="#12251e", tree_color="#0a1712", tree_density=22,
        stone=False, stone_color="#0a1511", rune_color="#9c8d5c",
        water=("#14342f", "#0b211d"), accent="#8fae86", overlay="marsh",
        vignette=0.62, haze="#8fae86",
    ),
    "pine": Scene(
        name="pine",
        sky=((0.0, "#0a1410"), (0.36, "#14251d"), (0.68, "#213c2d"), (1.0, "#34543f")),
        stars=130, aurora=("#8fae86", "#4c7560", "#b6c99a"),
        moon="#e6dccb", moon_pos=(2190, 190), moon_r=34,
        secunda=None,
        far=("#183024", 0.18, 0.07), mid=("#14281e", 0.0, 0.13),
        near=("#08140e", 0.0, 0.2),
        snow=True, snow_color="#d9dfc7", snow_line=1100,
        mist="#12241a", tree_color="#07110c", tree_density=54,
        stone=True, stone_color="#08120d", rune_color="#b8975a",
        water=None, accent="#8fae86", overlay="forest",
        vignette=0.6, haze="#8fae86",
    ),
    "coast": Scene(
        name="coast",
        sky=((0.0, "#07111b"), (0.34, "#102231"), (0.64, "#1c3b4f"), (1.0, "#2c5a6b")),
        stars=160, aurora=("#7bc6c8", "#3e7f8d", "#a9e0d4"),
        moon="#efe6d2", moon_pos=(2250, 210), moon_r=42,
        secunda="#c9c3ae",
        far=("#152b36", 0.0, 0.05), mid=("#182f37", 0.0, 0.09),
        near=("#0a1820", 0.0, 0.15),
        snow=False, snow_color="#e6dccb", snow_line=1150,
        mist="#142a32", tree_color="#09151a", tree_density=8,
        stone=True, stone_color="#0a151b", rune_color="#b8975a",
        water=("#173c4b", "#0b2029"), accent="#8fc9c0", overlay="coast",
        vignette=0.6, haze="#8fc9c0",
    ),
    "volcanic": Scene(
        name="volcanic",
        sky=((0.0, "#180d0b"), (0.34, "#341a16"), (0.64, "#5b2a20"), (1.0, "#8a452a")),
        stars=18, aurora=None,
        moon="#d98e5c", moon_pos=(2180, 230), moon_r=28,
        secunda=None,
        far=("#2a1713", 0.0, 0.07), mid=("#241310", 0.0, 0.14),
        near=("#120907", 0.0, 0.24),
        snow=False, snow_color="#d98e5c", snow_line=1200,
        mist="#2a1511", tree_color="#120907", tree_density=10,
        stone=True, stone_color="#140a08", rune_color="#d98e5c",
        water=None, accent="#d98e5c", overlay="volcanic",
        vignette=0.68, haze="#d98e5c",
    ),
    "autumn": Scene(
        name="autumn",
        sky=((0.0, "#0b1016"), (0.32, "#1b2630"), (0.62, "#3a3a32"), (1.0, "#64513a")),
        stars=120, aurora=None,
        moon="#efe0c2", moon_pos=(2210, 190), moon_r=36,
        secunda=None,
        far=("#252a27", 0.0, 0.06), mid=("#2b2920", 0.0, 0.12),
        near=("#15140f", 0.0, 0.2),
        snow=False, snow_color="#e6dccb", snow_line=1200,
        mist="#2a251a", tree_color="#1a140c", tree_density=30,
        stone=True, stone_color="#15110b", rune_color="#c9a86a",
        water=None, accent="#c28a4a", overlay="autumn",
        vignette=0.62, haze="#c28a4a",
    ),
    "stone": Scene(
        name="stone",
        sky=((0.0, "#090f15"), (0.36, "#14222c"), (0.66, "#273a42"), (1.0, "#4a5a56")),
        stars=150, aurora=("#6fd0b8", "#3e817f", "#b2d6bf"),
        moon="#e6dccb", moon_pos=(2250, 190), moon_r=35,
        secunda=None,
        far=("#1a2a31", 0.0, 0.05), mid=("#1b2c31", 0.0, 0.15),
        near=("#0c171c", 0.0, 0.26),
        snow=True, snow_color="#d7d3c4", snow_line=1080,
        mist="#18282c", tree_color="#0a1418", tree_density=14,
        stone=True, stone_color="#0a1418", rune_color="#c9a86a",
        water=None, accent="#c9a86a", overlay="stone",
        vignette=0.64, haze="#c9a86a",
    ),
    "glacier": Scene(
        name="glacier",
        sky=((0.0, "#08131c"), (0.34, "#102a38"), (0.64, "#1e4a5a"), (1.0, "#3a7480")),
        stars=140, aurora=("#8fe0d2", "#4d9eac", "#c4f0e2"),
        moon="#eef0e6", moon_pos=(2230, 200), moon_r=40,
        secunda="#cdd6cf",
        far=("#173744", 0.0, 0.05), mid=("#1b4654", 0.0, 0.11),
        near=("#0b202b", 0.0, 0.17),
        snow=True, snow_color="#e8f1ee", snow_line=1050,
        mist="#183a46", tree_color="#0a1c24", tree_density=10,
        stone=True, stone_color="#0b1a22", rune_color="#8fc9c0",
        water=("#1a4a5a", "#0c2833"), accent="#8fe0d2", overlay="glacier",
        vignette=0.62, haze="#8fe0d2",
    ),
}


def esc(value: str) -> str:
    return (value.replace("&", "&amp;").replace("<", "&lt;")
            .replace(">", "&gt;").replace('"', "&quot;"))


def ridge(rng: random.Random, base: int, amp: int, step: int = 55, floor: int = H) -> list[tuple[int, int]]:
    pts: list[tuple[int, int]] = []
    x = -60
    while x < W + 120:
        y = base + amp * (0.55 * math.sin(x / 310 + rng.uniform(0, 1.2))
                          + 0.30 * math.sin(x / 110 + rng.uniform(0, 1.3))
                          + rng.uniform(-0.22, 0.22))
        pts.append((x, int(y)))
        x += step + rng.randint(0, step // 3)
    pts.append((W + 80, floor + 140))
    pts.append((-60, floor + 140))
    return pts


def ridge_path(pts: list[tuple[int, int]]) -> str:
    return "M " + " L ".join(f"{x},{y}" for x, y in pts) + " Z"


def peak_paths(rng: random.Random, pts: list[tuple[int, int]], snow_line: int,
               color: str, density: float = 0.7) -> list[str]:
    out: list[str] = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if y1 > snow_line or y0 > snow_line:
            continue
        if rng.random() > density:
            continue
        if abs(x1 - x0) < 28:
            continue
        top = min(y0, y1) + 4
        left = x0 + (x1 - x0) * 0.18
        right = x0 + (x1 - x0) * 0.82
        mid = (x0 + x1) / 2
        out.append(f'<path d="M {left:.1f},{y0 + 12} L {mid:.1f},{top} '
                   f'L {right:.1f},{y1 + 12} L {mid:.1f},{top + 18} Z" fill="{color}"/>')
    return out


def pine(rng: random.Random, x: float, ground: float, s: float, color: str) -> str:
    h = s * (1.8 + rng.uniform(0.1, 1.0))
    w = s * (0.52 + rng.uniform(0.05, 0.35))
    trunk = f'<rect x="{x - s * 0.05:.1f}" y="{ground - h * 0.2:.1f}" width="{s * 0.1:.1f}" height="{h * 0.3:.1f}" fill="{color}"/>'
    tiers = []
    for i in range(4):
        ty = ground - h * (0.18 + i * 0.2)
        tw = w * (1.0 - i * 0.18)
        th = h * (0.42 - i * 0.05)
        tiers.append(f'<path d="M {x:.1f},{ty - th:.1f} L {x - tw:.1f},{ty:.1f} '
                     f'L {x + tw:.1f},{ty:.1f} Z" fill="{color}"/>')
    return trunk + "".join(tiers)


def standing_stone(rng: random.Random, x: int, ground: int, s: int,
                   color: str, rune: str) -> list[str]:
    lean = rng.randint(-s // 8, s // 8)
    top = ground - s
    out = [f'<path d="M {x - s // 3},{ground} L {x - s // 4 + lean},{top + s // 18} '
           f'L {x + s // 5 + lean},{top} L {x + s // 2},{ground} Z" fill="{color}"/>']
    # Decorative rune slit: a public-domain Elder Futhark stroke.
    cx = x + lean + rng.randint(-s // 8, s // 8)
    cy = top + s // 3
    if rng.random() > 0.35:
        out.append(f'<path d="M {cx - s // 10},{cy - s // 5} L {cx + s // 12},{cy + s // 6} '
                   f'M {cx - s // 9},{cy + s // 16} L {cx + s // 10},{cy - s // 8}" '
                   f'stroke="{rune}" stroke-width="{max(3, s // 22)}" fill="none"/>')
    return out


def scene_svg(scene: Scene) -> str:
    rng = random.Random(f"{SEED}:{scene.name}")
    parts: list[str] = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" '
        f'viewBox="0 0 {W} {H}">',
        "<defs>",
        '<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">',
    ]
    for offset, color in scene.sky:
        parts.append(f'<stop offset="{offset:.2f}" stop-color="{color}"/>')
    parts.append('</linearGradient>')
    parts.append(
        '<linearGradient id="mist" x1="0" y1="0" x2="0" y2="1">'
        f'<stop offset="0" stop-color="{scene.mist}" stop-opacity="0"/>'
        f'<stop offset="1" stop-color="{scene.mist}" stop-opacity="0.45"/>'
        '</linearGradient>')
    parts.append(
        '<radialGradient id="moonGlow" cx="0.5" cy="0.5" r="0.5">'
        f'<stop offset="0" stop-color="{scene.moon or "#e6dccb"}" stop-opacity="0.42"/>'
        f'<stop offset="1" stop-color="{scene.moon or "#e6dccb"}" stop-opacity="0"/>'
        '</radialGradient>')
    parts.append(
        '<linearGradient id="haze" x1="0" y1="0" x2="0" y2="1">'
        f'<stop offset="0" stop-color="{scene.haze}" stop-opacity="0"/>'
        f'<stop offset="1" stop-color="{scene.haze}" stop-opacity="0.22"/>'
        '</linearGradient>')
    parts.append(
        '<radialGradient id="vig" cx="0.5" cy="0.52" r="0.77">'
        f'<stop offset="0.48" stop-color="#000000" stop-opacity="0"/>'
        f'<stop offset="1" stop-color="#000000" stop-opacity="{scene.vignette:.2f}"/>'
        '</radialGradient>')
    parts.append('<filter id="soft" x="-20%" y="-20%" width="140%" height="140%">'
                 '<feGaussianBlur stdDeviation="22"/></filter>')
    parts.append("</defs>")
    parts.append(f'<rect width="{W}" height="{H}" fill="url(#sky)"/>')

    if scene.aurora:
        a, b, c = scene.aurora
        parts.append('<g filter="url(#soft)" opacity="0.8">')
        for i in range(5):
            base_y = 90 + i * 48 + rng.randint(-18, 18)
            amp = 70 + rng.randint(0, 60)
            pts = []
            x = -80
            while x <= W + 80:
                y = base_y + amp * math.sin(x / (330 + i * 45) + i * 0.7) + rng.randint(-8, 8)
                pts.append((x, y))
                x += 50
            d = "M " + " L ".join(f"{x},{y:.0f}" for x, y in pts)
            d += f" L {W + 80},0 L -80,0 Z"
            fill = (a, b, c)[i % 3]
            parts.append(f'<path d="{d}" fill="{fill}" opacity="{0.20 + 0.04 * (i % 3):.2f}"/>')
        parts.append("</g>")

    for _ in range(scene.stars):
        x = rng.uniform(0, W)
        y = rng.uniform(0, H * 0.62)
        r = rng.choice((1, 1, 1, 2, 2, 3))
        parts.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="#e6dccb" opacity="{rng.uniform(0.12, 0.55):.2f}"/>')

    if scene.moon:
        mx, my = scene.moon_pos
        parts.append(f'<circle cx="{mx}" cy="{my}" r="{scene.moon_r * 4.2}" fill="url(#moonGlow)"/>')
        parts.append(f'<circle cx="{mx}" cy="{my}" r="{scene.moon_r}" fill="{scene.moon}"/>')
        if scene.secunda:
            sx, sy = int(mx - scene.moon_r * 1.9), int(my + scene.moon_r * 1.4)
            parts.append(f'<circle cx="{sx}" cy="{sy}" r="{max(8, scene.moon_r // 3)}" fill="{scene.secunda}"/>')

    # Far, mid, near ridges. Scenes with water use a lower horizon.
    floor = H
    ranges = (scene.far, scene.mid, scene.near)
    ridge_pts = []
    for idx, (color, snow_amt, amp) in enumerate(ranges):
        base = int(H * (0.76 if idx == 0 else 0.80 if idx == 1 else 0.86))
        if scene.water:
            base -= 90 if idx < 2 else 40
        pts = ridge(rng, base, int(H * amp), step=48 + idx * 12, floor=floor)
        ridge_pts.append(pts)
        parts.append(f'<path d="{ridge_path(pts)}" fill="{color}"/>')
        if scene.snow and (snow_amt > 0 or idx == len(ranges) - 1):
            parts.extend(peak_paths(rng, pts, scene.snow_line, scene.snow_color,
                                    density=0.48 + snow_amt))

    parts.append(f'<rect x="0" y="{int(H * 0.58)}" width="{W}" height="{int(H * 0.20)}" fill="url(#mist)"/>')

    if scene.water:
        shore = int(H * (0.72 if scene.overlay == "coast" else 0.76))
        deep, shallow = scene.water
        parts.append(f'<rect x="0" y="{shore}" width="{W}" height="{H - shore}" fill="{deep}"/>')
        for band in range(7):
            y = shore + 18 + band * 42 + rng.randint(-8, 8)
            parts.append(f'<path d="M 0,{y} C {W * 0.25:.0f},{y - 10} {W * 0.55:.0f},{y + 11} {W},{y - 4}" '
                         f'stroke="{shallow}" stroke-width="{max(2, 8 - band)}" fill="none" opacity="{0.35 - band * 0.03:.2f}"/>')

    if scene.overlay == "marsh":
        for _ in range(90):
            x = rng.uniform(0, W)
            y = rng.uniform(H * 0.74, H)
            h = rng.uniform(12, 54)
            parts.append(f'<path d="M {x:.0f},{y:.0f} q {rng.uniform(-7, 7):.0f},{-h / 2:.0f} {rng.uniform(-4, 4):.0f},{-h:.0f}" '
                         f'stroke="#233f32" stroke-width="2" fill="none" opacity="0.75"/>')
        for _ in range(32):
            x = rng.uniform(0, W)
            y = rng.uniform(H * 0.58, H * 0.85)
            parts.append(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{rng.choice((2, 3, 4))}" fill="#b9d49a" opacity="{rng.uniform(0.25, 0.7):.2f}"/>')

    if scene.overlay == "coast":
        # Cliffs framing the sea and a few gulls.
        for side in (0, 1):
            cx = 120 if side == 0 else W - 130
            d = (f"M {cx - 190},{H} L {cx - 150},{H * 0.62} L {cx - 55},{H * 0.72} "
                 f"L {cx + 10},{H * 0.58} L {cx + 120},{H * 0.76} L {cx + 210},{H} Z")
            parts.append(f'<path d="{d}" fill="#08151b"/>')
        for i in range(7):
            x = 300 + i * 320 + rng.randint(-30, 30)
            y = 300 + rng.randint(-40, 40)
            parts.append(f'<path d="M {x},{y} q 12,-10 24,0 q 12,-10 24,0" stroke="#0b1a20" stroke-width="3" fill="none"/>')

    if scene.overlay == "volcanic":
        for _ in range(11):
            x = rng.uniform(0, W)
            y = rng.uniform(H * 0.76, H)
            w = rng.uniform(4, 16)
            d = f"M {x:.0f},{H} L {x + rng.uniform(-30, 30):.0f},{y:.0f} L {x + rng.uniform(20, 80):.0f},{y - rng.uniform(10, 80):.0f}"
            parts.append(f'<path d="{d}" stroke="#d98e5c" stroke-width="{w:.0f}" fill="none" opacity="0.6"/>')
        for _ in range(100):
            x = rng.uniform(0, W)
            y = rng.uniform(0, H * 0.75)
            parts.append(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{rng.choice((1, 2, 3))}" fill="#d98e5c" opacity="{rng.uniform(0.2, 0.6):.2f}"/>')

    if scene.overlay == "autumn":
        for _ in range(55):
            x = rng.uniform(0, W)
            y = rng.uniform(H * 0.35, H * 0.95)
            s = rng.uniform(3, 7)
            parts.append(f'<path d="M {x:.0f},{y:.0f} q {s:.0f},{-s:.0f} {2 * s:.0f},0 q {-s:.0f},{s:.0f} {-2 * s:.0f},0" '
                         f'fill="#c28a4a" opacity="{rng.uniform(0.2, 0.6):.2f}"/>')

    if scene.overlay == "stone":
        for i in range(4):
            x = 420 + i * 570 + rng.randint(-40, 40)
            top = 520 + rng.randint(-80, 80)
            parts.append(f'<path d="M {x},{H * 0.84} L {x - 40},{top} L {x + 20},{top + 50} '
                         f'L {x + 55},{H * 0.9} Z" fill="#0b171b" opacity="0.8"/>')
            parts.append(f'<rect x="{x + 6}" y="{top + 90}" width="6" height="{H * 0.84 - top - 90}" fill="#6fd0b8" opacity="0.24"/>')

    if scene.overlay == "glacier":
        for _ in range(26):
            x = rng.uniform(0, W)
            y = rng.uniform(H * 0.72, H)
            s = rng.uniform(18, 80)
            parts.append(f'<path d="M {x:.0f},{y:.0f} l {s * 0.35:.0f},{-s:.0f} l {s * 0.4:.0f},{s * 0.2:.0f} '
                         f'l {-s * 0.15:.0f},{s * 0.8:.0f} Z" fill="#8fe0d2" opacity="{rng.uniform(0.08, 0.26):.2f}"/>')

    # Tree line, clustered toward the horizon rather than evenly scattered.
    for _ in range(scene.tree_density):
        x = rng.uniform(-30, W + 30)
        ground = H * (0.83 + rng.uniform(0, 0.15))
        s = rng.uniform(16, 42) if rng.random() > 0.22 else rng.uniform(45, 74)
        parts.append(pine(rng, x, ground, s, scene.tree_color))

    if scene.stone:
        for _ in range(4):
            x = int(rng.uniform(180, W - 180))
            ground = int(H * (0.84 + rng.uniform(0, 0.1)))
            s = rng.randint(100, 190)
            parts.extend(standing_stone(rng, x, ground, s, scene.stone_color, scene.rune_color))

    # Foreground pines frame the composition.
    for x, s in ((60, 90), (170, 62), (W - 90, 105), (W - 210, 70), (W - 330, 48)):
        parts.append(pine(rng, x + rng.randint(-16, 16), H + 20, s, scene.tree_color))

    parts.append(f'<rect x="0" y="{int(H * 0.74)}" width="{W}" height="{int(H * 0.26)}" fill="url(#haze)"/>')
    parts.append(f'<rect width="{W}" height="{H}" fill="url(#vig)"/>')
    parts.append("</svg>")
    return "\n".join(parts) + "\n"


def rasterise(svg: Path, png: Path) -> None:
    subprocess.run(["rsvg-convert", "-w", str(W), "-h", str(H), "-o", str(png), str(svg)], check=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--all", action="store_true", help="generate every scene in assets/holds.json")
    parser.add_argument("--scene", action="append", choices=sorted(SCENES),
                        help="scene to generate (repeatable)")
    args = parser.parse_args()

    names: list[str]
    if args.all:
        holds = json.loads(HOLDS.read_text())
        names = []
        for hold in holds:
            if hold["scene"] not in names:
                names.append(hold["scene"])
    elif args.scene:
        names = list(dict.fromkeys(args.scene))
    else:
        names = ["tundra"]

    missing = [n for n in names if n not in SCENES]
    if missing:
        print(f"unknown scene(s): {', '.join(missing)}", file=sys.stderr)
        return 1

    ASSETS.mkdir(parents=True, exist_ok=True)
    for name in names:
        svg = ASSETS / f"{name}.svg"
        png = ASSETS / f"{name}.png"
        svg.write_text(scene_svg(SCENES[name]))
        try:
            rasterise(svg, png)
        except FileNotFoundError:
            print(f"rsvg-convert not found; wrote {svg}", file=sys.stderr)
            return 1
        print(f"{name}: {svg.relative_to(ROOT)} -> {png.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
