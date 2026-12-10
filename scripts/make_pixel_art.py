#!/usr/bin/env python3
"""Generate the Skyrim pixel rice art.

Everything is drawn on a 320x200 pixel canvas and upscaled with
nearest-neighbour resampling.  The output is deliberately hard-edged: no
anti-aliasing, no gradients, no imported game assets.

    python3 scripts/make_pixel_art.py --all
    python3 scripts/make_pixel_art.py --scene tundra
    python3 scripts/make_pixel_art.py --lock

The eight desktop images are 2560x1600 (16:10) so that a 1280x800 target is
exactly four screen pixels per source pixel.  The lock overlay is 1280x800
and keeps its centre transparent for the live desktop and hyprlock widgets.
"""
from __future__ import annotations

import argparse
import json
import math
import random
import struct
import zlib
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WALLS = ROOT / "themes" / "pixel" / "assets" / "wallpapers"
LOCK = ROOT / "themes" / "pixel" / "assets" / "lock"
HOLDS = ROOT / "assets" / "holds.json"
SEED = 20261210

W, H = 320, 200
WALL_SCALE = 8
LOCK_SCALE = 4

# 16-colour Skyrim palette.  Index order is part of the art contract: the
# generator and the docs use the same names.
PALETTE: tuple[tuple[int, int, int], ...] = (
    (7, 11, 15),      # 0  ink
    (10, 18, 24),     # 1  night
    (16, 28, 35),     # 2  deep water
    (26, 38, 48),     # 3  slate
    (36, 54, 64),     # 4  slate light
    (47, 63, 74),     # 5  steel shadow
    (78, 98, 109),    # 6  steel
    (139, 153, 165),  # 7  steel light
    (192, 199, 200),  # 8  bone
    (230, 220, 203),  # 9  parchment
    (184, 151, 90),   # 10 bronze
    (201, 168, 106),  # 11 gold
    (111, 208, 184),  # 12 rune teal
    (62, 143, 138),   # 13 deep teal
    (217, 142, 92),   # 14 ember
    (138, 69, 42),    # 15 rust
)
P = {name: i for i, name in enumerate(
    ("ink", "night", "deep", "slate", "slate_lt", "steel_shadow", "steel",
     "steel_lt", "bone", "parchment", "bronze", "gold", "teal", "teal_deep",
     "ember", "rust"))}


@dataclass(frozen=True)
class Scene:
    name: str
    sky: tuple[int, int, int, int]
    horizon: int
    water: bool
    aurora: bool
    moon: tuple[int, int, int, int]
    secunda: tuple[int, int, int, int] | None
    snow: bool
    trees: int
    stones: int
    tree_color: int
    ground: int
    accent: int
    fog: bool
    special: str | None


def scene(name: str) -> Scene:
    common = dict(snow=False, trees=0, stones=0, fog=False, special=None,
                  secunda=None, aurora=False, water=False)
    data = {
        "tundra": dict(
            sky=(P["ink"], P["night"], P["deep"], P["slate"]), horizon=116,
            aurora=True, moon=(254, 40, 5, P["parchment"]),
            secunda=(278, 54, 2, P["bone"]), snow=True, trees=18, stones=5,
            tree_color=P["ink"], ground=P["deep"], accent=P["teal"],
            fog=True, special="ring"),
        "marsh": dict(
            sky=(P["ink"], P["night"], P["deep"], P["teal_deep"]), horizon=108,
            water=True, moon=(64, 46, 4, P["bone"]), trees=0, stones=3,
            tree_color=P["ink"], ground=P["deep"], accent=P["teal_deep"],
            fog=True, special="deadwood"),
        "pine": dict(
            sky=(P["ink"], P["night"], P["deep"], P["slate"]), horizon=118,
            aurora=True, moon=(44, 48, 3, P["parchment"]), snow=True,
            trees=58, stones=2, tree_color=P["ink"], ground=P["deep"],
            accent=P["teal"], fog=True, special="forest"),
        "coast": dict(
            sky=(P["ink"], P["night"], P["deep"], P["steel_shadow"]),
            horizon=104, water=True, aurora=True,
            moon=(246, 42, 5, P["parchment"]),
            secunda=(274, 58, 2, P["bone"]), trees=5, stones=2,
            tree_color=P["ink"], ground=P["deep"], accent=P["teal"],
            fog=True, special="lighthouse"),
        "volcanic": dict(
            sky=(P["ink"], P["rust"], P["ember"], P["rust"]), horizon=112,
            moon=(244, 40, 3, P["ember"]), trees=5, stones=4,
            tree_color=P["ink"], ground=P["rust"], accent=P["ember"],
            fog=True, special="volcano"),
        "autumn": dict(
            sky=(P["ink"], P["night"], P["slate"], P["bronze"]), horizon=112,
            water=True, moon=(250, 38, 4, P["parchment"]),
            trees=30, stones=2, tree_color=P["rust"], ground=P["deep"],
            accent=P["bronze"], fog=True, special="autumn"),
        "stone": dict(
            sky=(P["ink"], P["night"], P["slate"], P["steel_shadow"]),
            horizon=118, aurora=True, moon=(236, 40, 4, P["parchment"]),
            snow=True, trees=12, stones=7, tree_color=P["ink"],
            ground=P["deep"], accent=P["gold"], fog=True, special="city"),
        "glacier": dict(
            sky=(P["ink"], P["night"], P["deep"], P["teal_deep"]),
            horizon=110, water=True, aurora=True,
            moon=(248, 38, 5, P["bone"]), secunda=(278, 56, 2, P["parchment"]),
            snow=True, trees=6, stones=3, tree_color=P["ink"],
            ground=P["deep"], accent=P["teal"], fog=True, special="ice"),
    }[name]
    return Scene(name=name, **{**common, **data})


SCENES = ("tundra", "marsh", "pine", "coast", "volcanic", "autumn", "stone",
          "glacier")


class Canvas:
    def __init__(self, w: int, h: int) -> None:
        self.w, self.h = w, h
        self.px = [[-1] * w for _ in range(h)]

    def put(self, x: int, y: int, c: int) -> None:
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[y][x] = c

    def rect(self, x: int, y: int, w: int, h: int, c: int) -> None:
        for yy in range(max(0, y), min(self.h, y + h)):
            row = self.px[yy]
            for xx in range(max(0, x), min(self.w, x + w)):
                row[xx] = c

    def hline(self, x: int, y: int, w: int, c: int) -> None:
        self.rect(x, y, w, 1, c)

    def vline(self, x: int, y: int, h: int, c: int) -> None:
        self.rect(x, y, 1, h, c)

    def dither(self, x: int, y: int, w: int, h: int, c: int,
               phase: int = 0, density: int = 2) -> None:
        for yy in range(max(0, y), min(self.h, y + h)):
            for xx in range(max(0, x), min(self.w, x + w)):
                if (xx + yy + phase) % density == 0:
                    self.px[yy][xx] = c

    def line(self, x0: int, y0: int, x1: int, y1: int, c: int) -> None:
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx = 1 if x0 < x1 else -1
        sy = 1 if y0 < y1 else -1
        err = dx + dy
        while True:
            self.put(x0, y0, c)
            if x0 == x1 and y0 == y1:
                return
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x0 += sx
            if e2 <= dx:
                err += dx
                y0 += sy

    def circle(self, cx: int, cy: int, r: int, c: int) -> None:
        for y in range(cy - r, cy + r + 1):
            for x in range(cx - r, cx + r + 1):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r * r + r // 2:
                    self.put(x, y, c)

    def poly(self, pts: list[tuple[int, int]], c: int) -> None:
        if not pts:
            return
        ys = [p[1] for p in pts]
        for y in range(max(0, min(ys)), min(self.h, max(ys) + 1)):
            xs: list[float] = []
            for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]):
                if y0 == y1:
                    continue
                if min(y0, y1) <= y < max(y0, y1):
                    xs.append(x0 + (y - y0) * (x1 - x0) / (y1 - y0))
            xs.sort()
            for i in range(0, len(xs) - 1, 2):
                for x in range(math.ceil(xs[i]), math.floor(xs[i + 1]) + 1):
                    self.put(x, y, c)


def ridge_points(rng: random.Random, base: int, amp: int, step: int = 4) -> list[tuple[int, int]]:
    pts: list[tuple[int, int]] = []
    phase1 = rng.uniform(0, 6.28)
    phase2 = rng.uniform(0, 6.28)
    for x in range(-8, W + 9, step):
        y = (base
             + amp * (0.58 * math.sin(x / 37 + phase1)
                      + 0.28 * math.sin(x / 13 + phase2))
             + rng.randint(-2, 2))
        pts.append((x, int(y)))
    return pts


def fill_ridge(cv: Canvas, rng: random.Random, base: int, amp: int, color: int,
               edge: int, snow: bool = False, snow_limit: int = 0,
               snow_color: int = P["parchment"], step: int = 4,
               bottom: int = H) -> list[tuple[int, int]]:
    pts = ridge_points(rng, base, amp, step)
    top: dict[int, int] = {}
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if x1 == x0:
            top[x0] = min(y0, y1)
            continue
        for x in range(max(0, x0), min(cv.w, x1 + 1)):
            y = round(y0 + (x - x0) * (y1 - y0) / (x1 - x0))
            top[x] = min(top.get(x, 10**9), y)
            cv.rect(x, y, 1, bottom - y, color)
    for x, y in top.items():
        if 0 <= y < bottom:
            cv.put(x, y, edge)
            if (x + y) % 3 == 0:
                cv.put(x, min(bottom - 1, y + 1), edge)
            if snow and y < snow_limit:
                cv.put(x, y, snow_color)
                if (x + y) % 2:
                    cv.put(x, y + 1, snow_color)
                if (x * 7 + y) % 11 == 0:
                    cv.put(x, y + 2, snow_color)
    return pts


def aurora(cv: Canvas, rng: random.Random, y0: int, color: int,
           bright: int) -> None:
    phase = rng.uniform(0, 6.28)
    for x in range(12, W - 8):
        y = y0 + int(6 * math.sin(x / 31 + phase) + 3 * math.sin(x / 9))
        for dy in range(0, 3):
            if rng.random() < 0.72:
                cv.put(x, y + dy, bright if dy == 0 and rng.random() < 0.3 else color)
        if x % 11 == 0:
            cv.put(x, y + 3, color)


def moon(cv: Canvas, rng: random.Random, x: int, y: int, r: int, color: int) -> None:
    cv.circle(x, y, r + 1, P["steel_shadow"])
    cv.circle(x, y, r, color)
    cv.dither(x - r, y - r, 2 * r + 1, 2 * r + 1, P["steel"], phase=1,
              density=3)
    if r >= 4:
        cv.put(x - 1, y - 1, P["steel_shadow"])
        cv.put(x + 1, y + 1, P["steel_shadow"])


def pine(cv: Canvas, rng: random.Random, x: int, ground: int, h: int,
         color: int, snow: int | None = None) -> None:
    trunk = max(1, h // 7)
    cv.rect(x, ground - trunk, 1, trunk, color)
    tiers = 3 if h < 13 else 4
    base = ground - trunk
    for i in range(tiers):
        y = base - i * max(2, h // (tiers + 1))
        half = max(1, (h // 3) - i)
        cv.poly([(x, y - max(2, h // 4)), (x - half, y), (x + half, y)], color)
        if snow is not None and i < 2 and rng.random() < 0.7:
            cv.put(x, y - 1, snow)
            cv.put(x - 1, y, snow)


def monolith(cv: Canvas, rng: random.Random, x: int, ground: int, h: int,
             w: int, color: int, rune: int) -> None:
    lean = rng.choice((-1, 0, 0, 1))
    pts = [(x - w // 2, ground), (x - w // 3 + lean, ground - h + 2),
           (x + w // 3 + lean, ground - h), (x + w // 2, ground)]
    cv.poly(pts, color)
    # Hard left highlight and right shadow give the monolith a readable
    # silhouette against snow, water and dark ground.
    cv.line(pts[0][0], pts[0][1], pts[1][0], pts[1][1], P["steel_lt"])
    cv.line(pts[2][0], pts[2][1], pts[3][0], pts[3][1], P["ink"])
    cv.line(x - w // 4 + lean, ground - h + 3, x - w // 4 + lean, ground - 2, rune)
    cv.line(x - w // 4 + lean, ground - h + 6, x + w // 5 + lean, ground - h + 9, rune)
    if rng.random() < 0.5:
        cv.line(x + w // 5 + lean, ground - h + 10, x - w // 5 + lean, ground - 2, rune)


def dead_tree(cv: Canvas, rng: random.Random, x: int, ground: int, h: int,
              color: int) -> None:
    cv.line(x, ground, x + rng.choice((-1, 0, 1)), ground - h, color)
    for i in range(3):
        yy = ground - h + 3 + i * max(2, h // 4)
        cv.line(x, yy, x + rng.choice((-1, 1)) * (2 + i), yy - 3 - i, color)


def snowflakes(cv: Canvas, rng: random.Random, n: int) -> None:
    for _ in range(n):
        x, y = rng.randrange(4, W - 4), rng.randrange(18, H - 4)
        cv.put(x, y, P["parchment"])
        if rng.random() < 0.22:
            cv.put(x, y + 1, P["bone"])


def embers(cv: Canvas, rng: random.Random, n: int) -> None:
    for _ in range(n):
        x, y = rng.randrange(5, W - 5), rng.randrange(30, H - 10)
        cv.put(x, y, P["ember"] if rng.random() < 0.6 else P["gold"])


def scene_art(sc: Scene) -> Canvas:
    rng = random.Random(f"{SEED}:pixel:{sc.name}")
    cv = Canvas(W, H)
    cv.rect(0, 0, W, H, P["ink"])

    # Sky: four hard bands with two-pixel dithered seams.
    bands = [0, 44, 82, sc.horizon]
    for i in range(4):
        cv.rect(0, bands[i], W, bands[i + 1] - bands[i] if i < 3 else H - bands[i],
                sc.sky[i])
        if i:
            cv.dither(0, bands[i] - 2, W, 4, sc.sky[i - 1], phase=i, density=2)

    # Top bar safe area: keep the first 18 rows calm.
    cv.rect(0, 0, W, 18, sc.sky[0])

    if sc.aurora:
        aurora(cv, rng, 34, sc.accent, P["bone"])
        aurora(cv, rng, 43, sc.accent, P["teal"])
        aurora(cv, rng, 52, P["teal_deep"], sc.accent)

    # Stars, sparse enough to read at 4x.
    for _ in range(90):
        x, y = rng.randrange(2, W - 2), rng.randrange(18, sc.horizon - 8)
        if (x + y) % 3:
            cv.put(x, y, P["bone"] if rng.random() < 0.25 else P["steel"])
        if rng.random() < 0.06:
            cv.put(x + 1, y, P["steel"])
            cv.put(x, y + 1, P["steel"])

    mx, my, mr, mc = sc.moon
    moon(cv, rng, mx, my, mr, mc)
    if sc.secunda:
        sx, sy, sr, scolor = sc.secunda
        moon(cv, rng, sx, sy, sr, scolor)

    # Distant mountains; snow reads as 1px caps, never a gradient.
    fill_ridge(cv, rng, sc.horizon - 22, 16, P["slate"], P["steel_shadow"],
               snow=sc.snow, snow_limit=sc.horizon - 18,
               snow_color=P["parchment"], step=3, bottom=H)
    fill_ridge(cv, rng, sc.horizon - 10, 12, P["deep"], P["slate"],
               snow=sc.snow, snow_limit=sc.horizon - 12,
               snow_color=P["bone"], step=3, bottom=H)
    mid_top = fill_ridge(cv, rng, sc.horizon + 1, 8, sc.ground,
                         P["steel_shadow"], step=3, bottom=H)

    # Mist at the foot of the ridges.
    if sc.fog:
        for _ in range(10):
            yy = rng.randrange(max(20, sc.horizon - 15), sc.horizon + 8)
            x = rng.randrange(-10, W)
            cv.dither(max(0, x), yy, rng.randrange(24, 90), 1, P["steel_shadow"],
                      phase=rng.randint(0, 1), density=2)

    if sc.water:
        cv.rect(0, sc.horizon, W, H - sc.horizon, P["deep"])
        for yy in range(sc.horizon, H, 3):
            cv.dither(0, yy, W, 1, P["slate"], phase=yy, density=2)
        for _ in range(24):
            y = rng.randrange(sc.horizon + 1, H - 1)
            x = rng.randrange(2, W - 8)
            cv.hline(x, y, rng.randrange(2, 9), P["steel_shadow"])
        # Moon path: broken, offset glints, never a vertical column.
        for yy in range(sc.horizon + 3, H, 11):
            width = 2 + (yy - sc.horizon) // 22
            cv.hline(mx - width // 2 + rng.randrange(-4, 5), yy,
                     width + rng.randrange(0, 3), P["bone"])
            if rng.random() < 0.35:
                cv.put(mx + rng.randrange(-8, 9), yy + rng.randrange(1, 4),
                       P["steel_lt"])
    else:
        # Ground with hard snow bands.  Sparse dither only; a full checker
        # reads as a transparency grid, not as snow.
        ground = P["slate"] if sc.snow else sc.ground
        cv.rect(0, sc.horizon + 6, W, H - sc.horizon - 6, ground)
        cv.dither(0, sc.horizon + 6, W, 3, P["steel_shadow"], density=2)
        if sc.snow:
            for _ in range(620):
                x, y = rng.randrange(W), rng.randrange(sc.horizon + 6, H)
                cv.put(x, y, P["bone"] if rng.random() < 0.55 else P["parchment"])
                if rng.random() < 0.18:
                    cv.put(min(W - 1, x + 1), y, P["bone"])
            for _ in range(18):
                x, y = rng.randrange(W), rng.randrange(sc.horizon + 7, H)
                cv.hline(x, y, rng.randrange(3, 12), P["parchment"])

    # Trees follow the near ridge, with a few behind the mid ridge.
    ground_at = {x: y for x, y in mid_top}
    for _ in range(sc.trees):
        x = rng.randrange(4, W - 4)
        ground = ground_at.get(x, sc.horizon + 4)
        h = rng.randrange(7, 23)
        if h < 10 and rng.random() < 0.4:
            continue
        pine(cv, rng, x, ground + 2, h, sc.tree_color,
             P["bone"] if sc.snow and rng.random() < 0.55 else None)

    # Standing stones.
    for _ in range(sc.stones):
        x = rng.randrange(30, W - 30)
        ground = min(H - 3, sc.horizon + rng.randrange(7, 31))
        h = rng.randrange(9, 20)
        monolith(cv, rng, x, ground, h, rng.randrange(4, 7),
                 P["steel_lt"], sc.accent)

    # Per-hold landmark.
    if sc.special == "ring":
        cx, cy = 152, sc.horizon + 14
        for i, dx in enumerate((-13, -8, -3, 3, 8, 13)):
            h = 9 + (3 - abs(i - 2)) * 2
            monolith(cv, rng, cx + dx, cy, h, 4, P["steel_lt"], sc.accent)
        cv.dither(cx - 15, cy, 31, 1, P["bronze"], density=2)
    elif sc.special == "deadwood":
        for _ in range(12):
            x = rng.randrange(10, W - 10)
            dead_tree(cv, rng, x, rng.randrange(sc.horizon + 2, H - 4),
                      rng.randrange(10, 25), P["ink"])
        for _ in range(10):
            cv.put(rng.randrange(30, W - 30), rng.randrange(sc.horizon + 2, H - 6),
                   P["teal"])
    elif sc.special == "lighthouse":
        x, base = 276, sc.horizon + 15
        cv.rect(x - 2, base - 24, 5, 24, P["ink"])
        cv.rect(x - 1, base - 22, 3, 4, P["steel_lt"])
        cv.rect(x - 1, base - 16, 3, 4, P["steel_lt"])
        cv.rect(x - 1, base - 26, 3, 3, P["gold"])
        cv.rect(x - 1, base - 26, 1, 1, P["parchment"])
        cv.dither(x - 24, base - 25, 23, 3, P["gold"], density=3)
    elif sc.special == "volcano":
        # Basalt shelf with hard lava seams.
        cv.rect(0, sc.horizon + 6, W, H - sc.horizon - 6, P["ink"])
        for _ in range(70):
            x = rng.randrange(W)
            y = rng.randrange(sc.horizon + 7, H)
            w = rng.randrange(3, 14)
            cv.hline(x, y, w, rng.choice((P["night"], P["slate"],
                                          P["steel_shadow"])))
        for _ in range(22):
            x = rng.randrange(8, W - 8)
            y = rng.randrange(sc.horizon + 8, H - 4)
            cv.line(x, y, min(W - 1, x + rng.choice((-5, -3, 3, 5))),
                    min(H - 1, y + rng.randrange(2, 7)), P["ember"])
            cv.line(x + 1, y, x + 1, min(H - 1, y + 2), P["gold"])
        cv.poly([(8, sc.horizon - 4), (52, sc.horizon - 34),
                 (96, sc.horizon - 4)], P["ink"])
        cv.line(52, sc.horizon - 33, 58, sc.horizon - 2, P["ember"])
        cv.line(55, sc.horizon - 25, 62, sc.horizon - 4, P["rust"])
        for _ in range(8):
            cv.dither(rng.randrange(20, 90), rng.randrange(sc.horizon, H - 4),
                      rng.randrange(2, 8), 1, P["gold"], density=2)
    elif sc.special == "autumn":
        for _ in range(22):
            x = rng.randrange(6, W - 6)
            y = rng.randrange(sc.horizon + 4, H - 8)
            h = rng.randrange(8, 20)
            cv.line(x, y, x, y - h, P["ink"])
            cv.dither(x - 3, y - h + 2, 7, 4, P["bronze"], density=2)
    elif sc.special == "city":
        for x, h in ((42, 22), (52, 34), (60, 18), (210, 26), (220, 16), (230, 30)):
            cv.rect(x, sc.horizon + 2 - h, 7, h, P["ink"])
            cv.rect(x + 2, sc.horizon + 4 - h, 2, 2, P["gold"])
    elif sc.special == "ice":
        for x, h in ((74, 16), (86, 24), (98, 12), (210, 18), (224, 12)):
            cv.poly([(x, sc.horizon + 2), (x + 5, sc.horizon + 2 - h),
                     (x + 10, sc.horizon + 2)], P["slate_lt"])
            cv.line(x + 5, sc.horizon + 2 - h, x + 5, sc.horizon + 2, P["bone"])

    if sc.name == "coast":
        # A small ship on the horizon.
        cv.rect(104, sc.horizon, 10, 1, P["ink"])
        cv.line(106, sc.horizon, 108, sc.horizon - 6, P["ink"])
        cv.line(108, sc.horizon - 6, 112, sc.horizon - 1, P["ink"])

    if sc.snow:
        snowflakes(cv, rng, 30)
    if sc.name == "volcanic":
        embers(cv, rng, 34)
    if sc.name == "marsh":
        for _ in range(12):
            cv.put(rng.randrange(8, W - 8), rng.randrange(30, sc.horizon),
                   P["teal"] if rng.random() < 0.4 else P["bone"])

    # A final 1px ink seam at the top keeps the bar legible.
    cv.hline(0, 0, W, P["ink"])
    return cv


def rune(cv: Canvas, x: int, y: int, scale: int, c: int, rng: random.Random) -> None:
    strokes = (
        ((0, 0, 0, 1), (0, 0, 1, 0), (0, 0.5, 0.8, 0.6)),
        ((0, 0, 0, 1), (0, 0, 0.8, 0.3), (0, 0.5, 0.8, 0.7)),
        ((0, 0, 0.8, 0.3), (0.8, 0.3, 0, 0.6), (0.8, 0.6, 0, 1)),
        ((0, 0, 0.8, 0.8), (0.8, 0, 0, 0.8)),
        ((0, 0, 0, 1), (0, 0.3, 0.8, 0.5)),
        ((0.8, 0, 0.8, 1), (0.8, 0, 0, 0.4), (0, 0.4, 0.8, 0.8)),
        ((0, 0.5, 0.8, 0), (0.8, 0, 0.8, 1)),
        ((0, 0, 0.8, 0.4), (0.8, 0.4, 0, 0.8), (0, 0.8, 0.8, 1)),
    )
    for x1, y1, x2, y2 in strokes[rng.randrange(len(strokes))]:
        cv.line(x + round(x1 * scale), y + round(y1 * scale),
                x + round(x2 * scale), y + round(y2 * scale), c)


def lock_art() -> Canvas:
    rng = random.Random(f"{SEED}:pixel:lock")
    cv = Canvas(W, H)
    cv.rect(0, 0, W, H, P["slate"])

    # Stone courses, drawn full-frame first.
    y = 0
    while y < H:
        rh = rng.randrange(8, 14)
        x = -rng.randrange(0, 12)
        while x < W:
            w = rng.randrange(12, 30)
            shade = rng.choice((P["slate"], P["steel_shadow"], P["night"],
                                P["slate_lt"]))
            cv.rect(x, y, w - 1, rh - 1, shade)
            cv.hline(x, y, w - 1, P["ink"])
            if rng.random() < 0.4:
                rune(cv, x + rng.randrange(2, max(3, w - 6)), y + 2,
                     rng.randrange(3, 6), P["bronze"], rng)
            x += w
        y += rh

    # Frost and cracks on the stone.
    for _ in range(80):
        x, yy = rng.randrange(0, W), rng.randrange(0, H)
        cv.put(x, yy, P["bone"] if rng.random() < 0.3 else P["teal_deep"])
    for _ in range(18):
        x, yy = rng.randrange(0, W), rng.randrange(0, H)
        for _ in range(rng.randrange(2, 5)):
            nx, ny = x + rng.choice((-2, -1, 1, 2)), yy + rng.randrange(2, 5)
            cv.line(x, yy, nx, ny, P["ink"])
            x, yy = nx, ny

    # Carve the transparent word-wall window.  The arch is stepped, not
    # rounded, so it stays honest at 4x.
    cv.rect(30, 42, 260, 126, -1)
    cv.rect(38, 34, 244, 8, -1)
    cv.rect(48, 26, 224, 8, -1)
    cv.rect(62, 20, 196, 6, -1)
    cv.rect(24, 42, 6, 126, -1)
    cv.rect(290, 42, 6, 126, -1)

    # A 2px bronze seam around the stone opening.
    for x0, y0, x1, y1 in ((30, 168, 290, 168), (30, 42, 30, 168),
                           (290, 42, 290, 168)):
        cv.line(x0, y0, x1, y1, P["bronze"])
    cv.line(48, 26, 272, 26, P["bronze"])
    cv.line(30, 42, 48, 26, P["bronze"])
    cv.line(290, 42, 272, 26, P["bronze"])
    cv.line(62, 20, 258, 20, P["bronze"])
    cv.line(48, 26, 62, 20, P["bronze"])
    cv.line(272, 26, 258, 20, P["bronze"])

    # The bottom word band: three rows of Elder Futhark-like strokes.
    for row in range(3):
        y = 174 + row * 8
        for i in range(10, W - 10, 8):
            rune(cv, i + (row % 2) * 4, y, 4, P["gold"] if row == 1 else P["bronze"], rng)
    cv.hline(30, 171, 260, P["gold"])
    cv.hline(30, 196, 260, P["ink"])

    # Cold edge light.
    for x in range(0, W):
        if (x // 3) % 2:
            cv.put(x, 0, P["parchment"])
            cv.put(x, H - 1, P["ink"])
    for y in range(0, H):
        if (y // 3) % 2:
            cv.put(0, y, P["steel_lt"])
            cv.put(W - 1, y, P["ink"])
    return cv


def chunk(tag: bytes, data: bytes) -> bytes:
    return (struct.pack(">I", len(data)) + tag + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))


def png(cv: Canvas, scale: int) -> bytes:
    w, h = cv.w * scale, cv.h * scale
    rows: list[bytes] = []
    for y in range(cv.h):
        row = bytearray()
        for c in cv.px[y]:
            if c < 0:
                rgba = bytes((0, 0, 0, 0))
            else:
                rgba = bytes(PALETTE[c]) + b"\xff"
            row += rgba * scale
        rows.extend([b"\x00" + bytes(row)] * scale)
    raw = b"".join(rows)
    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9))
            + chunk(b"IEND", b""))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--scene", choices=SCENES)
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--lock", action="store_true")
    args = ap.parse_args()
    if not (args.all or args.lock or args.scene):
        ap.error("choose --all, --scene NAME or --lock")

    WALLS.mkdir(parents=True, exist_ok=True)
    wanted = SCENES if args.all or args.lock else (args.scene,)
    if args.all or args.scene:
        for name in wanted:
            png_path = WALLS / f"{name}.png"
            png_path.write_bytes(png(scene_art(scene(name)), WALL_SCALE))
            print(f"wrote {png_path.relative_to(ROOT)}")
    if args.all or args.lock:
        LOCK.mkdir(parents=True, exist_ok=True)
        for name in ("wordwall.png", "wordwall-1280x800.png"):
            png_path = LOCK / name
            png_path.write_bytes(png(lock_art(), LOCK_SCALE))
            print(f"wrote {png_path.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
