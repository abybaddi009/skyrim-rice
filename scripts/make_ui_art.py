#!/usr/bin/env python3
"""Generate the GTK4 dialog / lock-screen art for both themes.

Everything is deterministic except the three approved model families
(realistic hold sigils, realistic corner filigree, realistic wordmark).
Model sources are fetched once into generated/ui/ and matted to the
contracted sizes; procedural fallbacks take over when a source is missing
or fails validation. The realistic wordmark is always typeset with Cinzel.

Usage:
    python3 scripts/make_ui_art.py
    python3 scripts/make_ui_art.py --only realistic
    python3 scripts/make_ui_art.py --only pixel --family moon
    python3 scripts/make_ui_art.py --verify
"""
from __future__ import annotations

import argparse
import json
import math
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONTS = ROOT / "assets/fonts"
CACHE = ROOT / "generated/ui"
GENERATE = ROOT / "scripts/generate_image.sh"
REAL_DIR = ROOT / "themes/realistic/assets/ui"
PIXEL_DIR = ROOT / "themes/pixel/assets/ui"
PIXEL_CONFIG = ROOT / "themes/pixel/.config"

# ---------------------------------------------------------------------------
# Palettes

INK = (7, 11, 15, 255)
NIGHT = (10, 18, 24, 255)
DEEP = (16, 28, 35, 255)
SLATE = (26, 38, 48, 255)
SLATE_LT = (36, 54, 64, 255)
STEEL_SHADOW = (47, 63, 74, 255)
STEEL = (78, 98, 109, 255)
STEEL_LT = (139, 153, 165, 255)
BONE = (192, 199, 200, 255)
PARCHMENT = (230, 220, 203, 255)
BRONZE = (184, 151, 90, 255)
GOLD = (201, 168, 106, 255)
HILITE = (228, 205, 151, 235)
EMBER = (217, 142, 92, 255)
CLEAR = (0, 0, 0, 0)

PIXEL_ORDER = (
    "ink", "night", "deep_water", "slate", "slate_light", "steel_shadow",
    "steel", "steel_light", "bone", "parchment", "bronze", "gold", "teal",
    "teal_deep", "ember", "rust",
)


def _hex_rgba(value: str) -> tuple[int, int, int, int]:
    value = value.lstrip("#")
    return (
        int(value[0:2], 16),
        int(value[2:4], 16),
        int(value[4:6], 16),
        255,
    )


def load_pixel_palette() -> dict[str, tuple[int, int, int, int]]:
    """Read the pixel theme's 16 declared colours from its own configs."""
    lua = (PIXEL_CONFIG / "wezterm/wezterm.lua").read_text(encoding="utf-8")
    found = dict(
        re.findall(r'local\s+(\w+)\s*=\s*"(#[0-9a-fA-F]{6})"', lua)
    )
    missing = [name for name in PIXEL_ORDER if name not in found]
    if missing:
        raise SystemExit(f"pixel palette is missing {', '.join(missing)}")
    return {name: _hex_rgba(found[name]) for name in PIXEL_ORDER}


PIXEL = load_pixel_palette()
PI, PN, PD, PS, PSL, PSH, PST, PSTL, PBONE, PPARCH, PBRONZE, PGOLD, \
    PTEAL, PTEALD, PEMBER, PRUST = (PIXEL[name] for name in PIXEL_ORDER)
PIXEL_RGB = [PIXEL[name][:3] for name in PIXEL_ORDER]
PIXEL_RGBA = [PIXEL[name] for name in PIXEL_ORDER]


# ---------------------------------------------------------------------------
# Shared helpers


def rgba_solid(size: tuple[int, int], colour: tuple[int, int, int, int]) -> Image.Image:
    return Image.new("RGBA", size, colour)


def content_bbox(image: Image.Image) -> tuple[int, int, int, int] | None:
    return image.getchannel("A").getbbox()


def recenter(image: Image.Image) -> Image.Image:
    """Shift the ink bbox to the exact centre of an unchanged canvas."""
    bbox = content_bbox(image)
    if bbox is None:
        return image
    cx = (bbox[0] + bbox[2]) / 2
    cy = (bbox[1] + bbox[3]) / 2
    dx = round(image.width / 2 - cx)
    dy = round(image.height / 2 - cy)
    if dx == 0 and dy == 0:
        return image
    out = Image.new("RGBA", image.size, CLEAR)
    out.paste(image, (dx, dy), image)
    return out


def normalize_square(image: Image.Image, size: int, margin: float = 0.03) -> Image.Image:
    """Crop to ink, pad into a square, then scale to `size` with equal margins."""
    bbox = content_bbox(image)
    if bbox is None:
        raise ValueError("empty image")
    content = image.crop(bbox)
    side = max(content.size)
    inner = max(1, round(size * (1 - 2 * margin)))
    scale = inner / side
    content = content.resize(
        (max(1, round(content.width * scale)), max(1, round(content.height * scale))),
        Image.Resampling.LANCZOS,
    )
    out = Image.new("RGBA", (size, size), CLEAR)
    out.alpha_composite(
        content,
        ((size - content.width) // 2, (size - content.height) // 2),
    )
    return out


def mask_outline(mask: Image.Image, stroke_px: int) -> Image.Image:
    """Outline a filled mask, centred on its edge."""
    stroke_px = max(1, int(stroke_px))
    grown = mask.filter(ImageFilter.MaxFilter(2 * stroke_px + 1))
    eroded = mask.filter(ImageFilter.MinFilter(2 * stroke_px + 1))
    return ImageChops.subtract(grown, eroded)


class Pen:
    """Supersampled pen whose coordinates are final-image pixels."""

    def __init__(self, width: int, height: int, scale: int = 4,
                 coord: float = 1.0):
        self.w = width
        self.h = height
        self.k = scale
        self.c = coord
        self.stroke_bevel = coord >= 1.0
        self.im = Image.new("RGBA", (width * scale, height * scale), CLEAR)
        self.d = ImageDraw.Draw(self.im)

    def pt(self, x: float, y: float) -> tuple[float, float]:
        return (x * self.c * self.k, y * self.c * self.k)

    def line(
        self,
        points,
        fill=GOLD,
        width: float = 2,
        bevel: bool = True,
        joint: str = "curve",
    ) -> None:
        pts = [self.pt(x, y) for x, y in points]
        if len(pts) < 2:
            return
        if bevel and self.stroke_bevel:
            off = 0.5 * self.k
            self.d.line(
                [(x + off, y + off) for x, y in pts],
                fill=STEEL_SHADOW,
                width=max(1, round((width + 0.8) * self.c * self.k)),
                joint=joint,
            )
        self.d.line(
            pts,
            fill=fill,
            width=max(1, round(width * self.c * self.k)),
            joint=joint,
        )
        if bevel and self.stroke_bevel:
            off = 0.28 * self.k
            self.d.line(
                [(x - off, y - off) for x, y in pts],
                fill=HILITE,
                width=max(1, round(width * 0.38 * self.c * self.k)),
                joint=joint,
            )

    def arc(
        self,
        cx: float,
        cy: float,
        r: float,
        a0: float,
        a1: float,
        fill=GOLD,
        width: float = 2,
        bevel: bool = True,
    ) -> None:
        n = max(8, int(abs(a1 - a0) / 2.5))
        pts = [
            (
                cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
                cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n)),
            )
            for i in range(n + 1)
        ]
        self.line(pts, fill=fill, width=width, bevel=bevel, joint="curve")

    def circle(self, cx: float, cy: float, r: float, fill=GOLD, width: float = 2,
               bevel: bool = True) -> None:
        self.arc(cx, cy, r, 0, 360, fill=fill, width=width, bevel=bevel)

    def dot(self, cx: float, cy: float, r: float, fill=GOLD) -> None:
        k = self.c * self.k
        self.d.ellipse(
            [(cx - r) * k + 1.5, (cy - r) * k + 1.5,
             (cx + r) * k + 1.5, (cy + r) * k + 1.5],
            fill=STEEL_SHADOW,
        )
        self.d.ellipse(
            [((cx - r) * k), ((cy - r) * k), ((cx + r) * k), ((cy + r) * k)],
            fill=fill,
        )
        self.d.ellipse(
            [((cx - r * 0.5) * k), ((cy - r * 0.5) * k),
             ((cx + r * 0.05) * k), ((cy + r * 0.05) * k)],
            fill=HILITE,
        )

    def rrect(self, box, radius: float, fill=None, outline=GOLD,
              width: float = 2) -> None:
        x0, y0, x1, y1 = (v * self.c * self.k for v in box)
        rad = radius * self.c * self.k
        if fill is not None:
            self.d.rounded_rectangle([x0, y0, x1, y1], radius=rad, fill=fill)
        if outline is not None:
            off = 0.5 * self.k
            self.d.rounded_rectangle(
                [x0 + off, y0 + off, x1 + off, y1 + off],
                radius=rad,
                outline=STEEL_SHADOW,
                width=max(1, round((width + 0.8) * self.c * self.k)),
            )
            self.d.rounded_rectangle(
                [x0, y0, x1, y1],
                radius=rad,
                outline=outline,
                width=max(1, round(width * self.c * self.k)),
            )

    def finish(self) -> Image.Image:
        return self.im.resize((self.w, self.h), Image.Resampling.LANCZOS)


def spiral(
    pen: Pen,
    cx: float,
    cy: float,
    r0: float,
    r1: float,
    turns: float,
    a0: float,
    colour=GOLD,
    w0: float = 2,
    w1: float = 0.8,
) -> None:
    """Variable-width spiral, one segment at a time so the line tapers."""
    n = max(24, int(90 * turns))
    prev = None
    for i in range(n + 1):
        t = i / n
        angle = math.radians(a0 + 360 * turns * t)
        r = r0 + (r1 - r0) * t
        point = (cx + r * math.cos(angle), cy + r * math.sin(angle))
        if prev is not None:
            pen.line([prev, point], fill=colour, width=w0 + (w1 - w0) * t,
                     bevel=False)
        prev = point


# ---------------------------------------------------------------------------
# Realistic icons (drawn at 4x, downscaled)

ICON_NAMES_48 = (
    "scan-48", "wifi-48", "wifi-off-48", "bluetooth-48", "bluetooth-off-48",
    "power-48", "mic-48", "mic-muted-48", "brightness-48", "chevron-24",
)
ICON_NAMES_24 = (
    "scan-24", "wifi-24", "wifi-off-24", "bluetooth-24", "bluetooth-off-24",
    "power-24", "mic-24", "mic-muted-24", "brightness-24",
)


def icon_pen(size: int) -> Pen:
    """48-space design coordinates, supersampled to the requested size."""
    return Pen(size, size, scale=4, coord=size / 48)


def icon_pen24() -> Pen:
    """Native 24 px design space: 2 px bronze strokes, no coordinate squeeze."""
    return Pen(24, 24, scale=8, coord=1.0)


def real_scan24() -> Image.Image:
    """Flat 24 px radar: one 210-degree arc, centre dot, 45-degree sweep."""
    p = icon_pen24()
    # A single arc, open at the lower left, swept at -45 degrees.
    p.arc(12, 12, 9.5, 210, 420, GOLD, 2.2, bevel=False)
    a = math.radians(-45)
    p.line(
        [(12, 12), (12 + 12.4 * math.cos(a), 12 + 12.4 * math.sin(a))],
        GOLD,
        2.4,
        bevel=False,
    )
    r = 2.4
    p.d.ellipse([(12 - r) * p.k, (12 - r) * p.k,
                 (12 + r) * p.k, (12 + r) * p.k], fill=GOLD)
    return finish_icon(p)


def real_wifi24(off: bool = False) -> Image.Image:
    p = icon_pen24()
    cx, cy = 12, 20.3
    colours = ((STEEL_LT, STEEL_LT, STEEL_LT) if off
               else (GOLD, STEEL_LT, GOLD))
    for radius, colour in zip((5.0, 8.0, 10.5), colours):
        p.arc(cx, cy, radius, 210, 330, colour, 2)
    p.dot(cx, cy, 2.2, GOLD if not off else STEEL_LT)
    if off:
        p.line([(3, 3.5), (21, 20)], GOLD, 2.5)
    return finish_icon(p)


def real_bluetooth24(off: bool = False) -> Image.Image:
    p = icon_pen24()
    colour = STEEL_LT if off else GOLD
    p.line(
        [(12, 3.5), (20, 9.2), (4, 14.5), (4, 9.6), (20, 14.8), (12, 20.4), (12, 3.5)],
        colour,
        2,
    )
    p.line([(12, 9.2), (16, 12), (12, 14.8)], STEEL if off else STEEL_LT, 1.4)
    if off:
        p.line([(3.5, 3.5), (20.5, 20)], GOLD, 2.5)
    return finish_icon(p)


def real_power24() -> Image.Image:
    p = icon_pen24()
    p.arc(12, 13, 8.5, -55, 235, GOLD, 2)
    p.line([(12, 2.5), (12, 12)], GOLD, 2.6)
    return finish_icon(p)


def real_mic24(muted: bool = False) -> Image.Image:
    p = icon_pen24()
    main = STEEL_LT if muted else GOLD
    p.rrect((8.8, 2.5, 15.2, 13), 3.1, outline=main, width=2)
    for y in (6, 9):
        p.line([(10.5, y), (13.5, y)], STEEL, 1.2, bevel=False)
    p.arc(12, 11, 7.2, 15, 165, main, 2)
    p.line([(12, 18.2), (12, 21)], main, 2)
    p.line([(6.8, 21.8), (17.2, 21.8)], STEEL_LT, 2)
    if muted:
        p.line([(3.5, 3.5), (20.5, 20)], GOLD, 2.5)
    return finish_icon(p)


def real_brightness24() -> Image.Image:
    p = icon_pen24()
    p.circle(12, 12, 5.0, GOLD, 2)
    for i in range(8):
        a = math.radians(i * 45)
        p.line(
            [(12 + 7.6 * math.cos(a), 12 + 7.6 * math.sin(a)),
             (12 + 9.8 * math.cos(a), 12 + 9.8 * math.sin(a))],
            GOLD,
            2,
        )
    p.dot(12, 12, 1.6, STEEL_LT)
    return finish_icon(p)


def finish_icon(p: Pen) -> Image.Image:
    """Downscale, drop LANCZOS ringing, and centre the 24/48 px icon."""
    image = p.finish()
    alpha = image.getchannel("A").point(lambda v: v if v >= 12 else 0)
    image.putalpha(alpha)
    return recenter(image)


def real_scan(size: int = 48) -> Image.Image:
    if size == 24:
        return real_scan24()
    p = icon_pen(size)
    cx, cy = 24, 29
    p.arc(cx, cy, 7.5, 208, 332, STEEL_LT, 2)
    p.arc(cx, cy, 14.5, 208, 332, GOLD, 2)
    ex = cx + 17 * math.cos(math.radians(-38))
    ey = cy + 17 * math.sin(math.radians(-38))
    p.line([(cx, cy), (ex, ey)], GOLD, 2)
    p.dot(cx, cy, 2.2, GOLD)
    return finish_icon(p)


def real_wifi(off: bool = False, size: int = 48) -> Image.Image:
    if size == 24:
        return real_wifi24(off)
    p = icon_pen(size)
    cx, cy = 24, 38
    if off:
        p.arc(cx, cy, 6.5, 212, 328, STEEL_LT, 2)
        p.arc(cx, cy, 12.5, 212, 328, STEEL_LT, 2)
        p.arc(cx, cy, 18.5, 212, 328, STEEL_LT, 2)
    else:
        p.arc(cx, cy, 6.5, 212, 328, GOLD, 2)
        p.arc(cx, cy, 12.5, 212, 328, STEEL_LT, 2)
        p.arc(cx, cy, 18.5, 212, 328, GOLD, 2)
    p.dot(cx, cy, 2.1, GOLD if not off else STEEL_LT)
    if off:
        p.line([(14, 13), (35, 37)], GOLD, 2.4)
    return finish_icon(p)


def real_bluetooth(off: bool = False, size: int = 48) -> Image.Image:
    if size == 24:
        return real_bluetooth24(off)
    p = icon_pen(size)
    colour = STEEL_LT if off else GOLD
    p.line(
        [(24, 8), (33, 17), (15, 31), (15, 17), (33, 31), (24, 40), (24, 8)],
        colour,
        2,
    )
    p.line([(24, 17), (28.5, 21), (24, 24)], STEEL_LT if not off else STEEL, 1.4)
    if off:
        p.line([(13, 13), (36, 37)], GOLD, 2.4)
    return finish_icon(p)


def real_power(size: int = 48) -> Image.Image:
    if size == 24:
        return real_power24()
    p = icon_pen(size)
    p.arc(24, 26, 14, -55, 235, GOLD, 2)
    p.line([(24, 7), (24, 24)], GOLD, 2.4)
    return finish_icon(p)


def real_mic(muted: bool = False, size: int = 48) -> Image.Image:
    if size == 24:
        return real_mic24(muted)
    p = icon_pen(size)
    main = STEEL_LT if muted else GOLD
    p.rrect((19, 7, 29, 25), 5, outline=main, width=2)
    for y in (12, 16, 20):
        p.line([(21, y), (27, y)], STEEL, 1.2, bevel=False)
    p.arc(24, 19, 11.5, 15, 165, main, 2)
    p.line([(24, 30.5), (24, 38)], main, 2)
    p.line([(17, 40), (31, 40)], STEEL_LT, 2)
    if muted:
        p.line([(14, 12), (35, 37)], GOLD, 2.4)
    return finish_icon(p)


def real_brightness(size: int = 48) -> Image.Image:
    if size == 24:
        return real_brightness24()
    p = icon_pen(size)
    p.circle(24, 24, 8, GOLD, 2)
    for i in range(8):
        a = math.radians(i * 45)
        p.line(
            [(24 + 12 * math.cos(a), 24 + 12 * math.sin(a)),
             (24 + 17.5 * math.cos(a), 24 + 17.5 * math.sin(a))],
            GOLD,
            2,
        )
    p.dot(24, 24, 2.3, STEEL_LT)
    return finish_icon(p)


def real_chevron() -> Image.Image:
    p = icon_pen24()
    p.line([(3, 7), (12, 17.5), (21, 7)], GOLD, 2.4)
    return finish_icon(p)


def real_cloud_base(p: Pen, lift: float = 0) -> None:
    k = p.k
    mask = Image.new("L", p.im.size, 0)
    md = ImageDraw.Draw(mask)
    for cx, cy, r in ((16, 28 - lift, 7.5), (25, 25 - lift, 9.5),
                      (34, 28 - lift, 7.5)):
        md.ellipse(
            [((cx - r) * k), ((cy - r) * k), ((cx + r) * k), ((cy + r) * k)],
            fill=255,
        )
    md.rectangle(
        [16 * k, (26 - lift) * k, 34 * k, (33 - lift) * k],
        fill=255,
    )
    shadow = ImageChops.offset(mask_outline(mask, round(2 * k)), round(0.6 * k), round(0.6 * k))
    p.im.paste(rgba_solid(p.im.size, STEEL_SHADOW), (0, 0), shadow)
    outline = mask_outline(mask, round(2 * k))
    p.im.paste(rgba_solid(p.im.size, GOLD), (0, 0), outline)


def real_weather(kind: str) -> Image.Image:
    p = Pen(48, 48)
    if kind == "clear":
        p.circle(24, 24, 8.5, GOLD, 2)
        for i in range(8):
            a = math.radians(i * 45 + 22.5)
            p.line(
                [(24 + 12.5 * math.cos(a), 24 + 12.5 * math.sin(a)),
                 (24 + 18 * math.cos(a), 24 + 18 * math.sin(a))],
                GOLD, 2,
            )
    elif kind == "cloud":
        real_cloud_base(p)
    elif kind == "rain":
        real_cloud_base(p, lift=5)
        for x in (18, 24, 30):
            p.line([(x + 1.5, 34), (x - 1.5, 42)], GOLD, 2)
    elif kind == "snow":
        real_cloud_base(p, lift=5)
        for cx, cy in ((17.5, 38), (24, 41), (30.5, 38)):
            for a in (0, 60, 120):
                rad = math.radians(a)
                p.line(
                    [(cx - 2.4 * math.cos(rad), cy - 2.4 * math.sin(rad)),
                     (cx + 2.4 * math.cos(rad), cy + 2.4 * math.sin(rad))],
                    GOLD, 1.3, bevel=False,
                )
    elif kind == "fog":
        p.line([(11, 16), (20, 14), (29, 16), (37, 14)], STEEL_LT, 2)
        p.line([(9, 24), (19, 26), (30, 24), (39, 26)], GOLD, 2)
        p.line([(12, 32), (21, 30), (30, 32), (37, 30)], STEEL_LT, 2)
        p.line([(10, 39), (20, 41), (29, 39), (38, 41)], GOLD, 2)
    else:
        raise ValueError(kind)
    return recenter(p.finish())


# --- moons -----------------------------------------------------------------

MOON_PHASES = (0.0, 0.25, 0.5, 0.75, 1.0, 0.75, 0.5, 0.25)


def real_moon(index: int) -> Image.Image:
    k = 4
    S = 48 * k
    cx = cy = 24 * k
    r = 20 * k
    base = Image.new("RGBA", (S, S), CLEAR)
    disc = Image.new("L", (S, S), 0)
    ImageDraw.Draw(disc).ellipse(
        [cx - r, cy - r, cx + r, cy + r], fill=255
    )
    base.paste(rgba_solid((S, S), STEEL), (0, 0), disc)

    f = MOON_PHASES[index]
    waxing = index <= 4
    if f > 0:
        w = r * math.cos(math.pi * f)
        limb = [
            (cx + r * math.cos(math.radians(t)), cy + r * math.sin(math.radians(t)))
            for t in range(-90, 91, 3)
        ]
        term = []
        for y in range(90, -91, -3):
            t = y / 90
            dy = cy + r * t
            span = math.sqrt(max(0.0, 1 - t * t))
            term.append((cx + w * span, dy))
        poly = limb + term
        if not waxing:
            poly = [(2 * cx - x, y) for x, y in poly]
        lit = Image.new("L", (S, S), 0)
        ImageDraw.Draw(lit).polygon(poly, fill=255)
        lit = ImageChops.multiply(lit, disc)
        base.paste(rgba_solid((S, S), GOLD), (0, 0), lit)

    d = ImageDraw.Draw(base)
    d.ellipse(
        [cx - r, cy - r, cx + r, cy + r],
        outline=BRONZE,
        width=round(2 * k),
    )
    # single top-left light on the rim
    d.arc(
        [cx - r, cy - r, cx + r, cy + r],
        start=195,
        end=260,
        fill=HILITE,
        width=max(1, round(0.9 * k)),
    )
    return recenter(base.resize((48, 48), Image.Resampling.LANCZOS))


# --- constellations --------------------------------------------------------

CONSTELLATIONS = {
    "mage": {
        "stars": {
            "head": (50, 14), "left_hood": (41, 24), "right_hood": (59, 24),
            "left_hand": (28, 22), "right_hand": (72, 22),
            "left_shoulder": (36, 38), "right_shoulder": (64, 38),
            "staff_top": (79, 13), "staff_mid": (76, 50), "staff_low": (72, 86),
            "waist": (50, 56), "left_foot": (38, 86), "right_foot": (60, 86),
        },
        "edges": [
            ("head", "left_hood"), ("head", "right_hood"),
            ("left_hood", "left_shoulder"), ("right_hood", "right_shoulder"),
            ("left_shoulder", "waist"), ("right_shoulder", "waist"),
            ("left_shoulder", "left_hand"), ("right_shoulder", "right_hand"),
            ("waist", "left_foot"), ("waist", "right_foot"),
            ("staff_top", "staff_mid"), ("staff_mid", "staff_low"),
            ("right_hand", "staff_mid"),
        ],
    },
    "warrior": {
        "stars": {
            "tip": (50, 10), "left_guard": (34, 34), "right_guard": (66, 34),
            "left_blade": (40, 54), "right_blade": (60, 54),
            "guard_left": (25, 58), "guard_right": (75, 58),
            "grip": (50, 68), "pommel": (50, 86),
            "left_wing": (18, 44), "right_wing": (82, 44),
        },
        "edges": [
            ("tip", "left_guard"), ("tip", "right_guard"),
            ("left_guard", "left_blade"), ("right_guard", "right_blade"),
            ("left_blade", "guard_left"), ("right_blade", "guard_right"),
            ("left_guard", "guard_left"), ("right_guard", "guard_right"),
            ("left_blade", "grip"), ("right_blade", "grip"),
            ("grip", "pommel"),
            ("guard_left", "left_wing"), ("guard_right", "right_wing"),
        ],
    },
    "thief": {
        "stars": {
            "upper_tip": (76, 12), "upper_limb": (64, 26),
            "mid_limb": (58, 46), "lower_limb": (62, 66),
            "lower_tip": (74, 86), "string_top": (34, 18),
            "string_mid": (26, 50), "string_bottom": (34, 82),
            "arrow_head": (86, 42), "arrow_mid": (58, 50),
            "fletch": (18, 62), "fletch_up": (16, 52),
        },
        "edges": [
            ("upper_tip", "upper_limb"), ("upper_limb", "mid_limb"),
            ("mid_limb", "lower_limb"), ("lower_limb", "lower_tip"),
            ("string_top", "string_mid"), ("string_mid", "string_bottom"),
            ("string_top", "upper_tip"), ("string_bottom", "lower_tip"),
            ("fletch", "arrow_mid"), ("arrow_mid", "arrow_head"),
            ("fletch", "fletch_up"),
        ],
    },
}


def star_burst(draw: ImageDraw.ImageDraw, x: float, y: float, r: float,
               colour=GOLD) -> None:
    draw.line([(x - r, y), (x + r, y)], fill=colour, width=max(1, round(r * 0.28)))
    draw.line([(x, y - r), (x, y + r)], fill=colour, width=max(1, round(r * 0.28)))
    draw.line(
        [(x - r * 0.45, y - r * 0.45), (x + r * 0.45, y + r * 0.45)],
        fill=colour, width=max(1, round(r * 0.18)),
    )
    draw.line(
        [(x - r * 0.45, y + r * 0.45), (x + r * 0.45, y - r * 0.45)],
        fill=colour, width=max(1, round(r * 0.18)),
    )
    draw.ellipse([x - r * 0.22, y - r * 0.22, x + r * 0.22, y + r * 0.22],
                 fill=PARCHMENT)


def real_constellation(kind: str) -> Image.Image:
    data = CONSTELLATIONS[kind]
    p = Pen(512, 512, scale=2)
    m = 80
    span = 512 - 2 * m
    pts = {name: (m + x * span / 100, m + y * span / 100)
           for name, (x, y) in data["stars"].items()}
    for a, b in data["edges"]:
        p.line([pts[a], pts[b]], PARCHMENT, 2.2, bevel=False)
    d = p.d
    for name, (x, y) in pts.items():
        star_burst(d, x * p.k, y * p.k, 9 * p.k)
    return normalize_square(p.finish(), 512, margin=0.05)


# --- rules -----------------------------------------------------------------


def real_rule_ornament() -> Image.Image:
    p = Pen(1200, 32)
    p.line([(44, 16), (80, 16)], STEEL, 1.2)
    p.line([(1120, 16), (1156, 16)], STEEL, 1.2)
    p.line([(80, 16), (1120, 16)], GOLD, 2)
    for x, direction in ((80, 1), (1120, -1)):
        p.line([(x, 10), (x, 22)], BRONZE, 1.6, bevel=False)
        p.dot(x + direction * 8, 16, 1.5, GOLD)
    p.line([(600, 4), (618, 16), (600, 28), (582, 16), (600, 4)], BRONZE, 2)
    p.line([(600, 9), (610, 16), (600, 23), (590, 16), (600, 9)], GOLD, 1.4)
    for direction in (-1, 1):
        p.arc(600 + direction * 40, 16, 9, 20 if direction > 0 else 160,
              340 if direction > 0 else 200, STEEL_LT, 1.4, bevel=False)
    p.dot(600, 16, 2.2, PARCHMENT)
    return recenter(p.finish())


def real_rule_thin() -> Image.Image:
    p = Pen(1200, 8)
    p.line([(48, 4), (1152, 4)], BRONZE, 1, bevel=False)
    p.line([(48, 3), (580, 3)], STEEL, 0.8, bevel=False)
    p.line([(620, 5), (1152, 5)], STEEL, 0.8, bevel=False)
    p.line([(594, 4), (600, 1.8), (606, 4), (600, 6.2), (594, 4)], GOLD, 1,
           bevel=False)
    return recenter(p.finish())


# --- procedural fallbacks --------------------------------------------------

HOLD_MOTIFS = {
    1: "a rearing horse (Whiterun)",
    2: "a marsh reed (Morthal)",
    3: "a lone pine (Falkreath)",
    4: "a wolf's head (Solitude)",
    5: "a bear's head (Windhelm)",
    6: "a falcon (Riften)",
    7: "a ram's head (Markarth)",
    8: "a snowflake (Winterhold)",
}


def real_hold_fallback(index: int) -> Image.Image:
    p = Pen(512, 512, scale=2)
    u = 5.12  # design units 0..100

    def q(x, y):
        return (x * u, y * u)

    gold, steel = GOLD, STEEL_LT
    if index == 1:  # horse profile
        p.line([q(30, 86), q(30, 58), q(37, 39), q(50, 31), q(61, 22),
                q(66, 9), q(73, 20), q(82, 25), q(80, 34), q(70, 38),
                q(67, 50), q(73, 62), q(67, 78), q(52, 86), q(30, 86)],
               gold, 4)
        p.line([q(38, 42), q(30, 35), q(24, 25)], steel, 2.5)
        p.line([q(56, 30), q(60, 44), q(58, 58)], steel, 2)
        p.dot(62.5, 34.5, 1.8, PARCHMENT)
    elif index == 2:  # marsh reed
        p.line([q(50, 90), q(52, 52), q(48, 26)], gold, 3)
        p.arc(46, 22, 7, 0, 360, gold, 3)
        p.arc(54, 32, 6, 0, 360, steel, 2.5)
        p.line([q(45, 20), q(47, 10), q(49, 20)], gold, 2)
        p.line([q(53, 30), q(55, 21), q(57, 30)], gold, 2)
        for y in (82, 88):
            p.line([q(30, y), q(42, y - 2)], steel, 2)
            p.line([q(58, y - 2), q(70, y)], steel, 2)
    elif index == 3:  # pine
        for top, bottom, half in ((13, 38, 20), (28, 54, 26), (43, 70, 31)):
            p.line([q(50, top), q(50 - half, bottom), q(50, bottom - 5),
                    q(50 + half, bottom), q(50, top)], gold, 2.6)
        p.line([q(50, 66), q(50, 88)], steel, 3)
    elif index == 4:  # wolf
        p.line([q(28, 72), q(24, 48), q(32, 31), q(39, 40), q(50, 33),
                q(61, 40), q(68, 31), q(76, 48), q(72, 72), q(50, 90),
                q(28, 72)], gold, 3)
        p.line([q(38, 56), q(44, 58)], steel, 2)
        p.line([q(56, 58), q(62, 56)], steel, 2)
        p.line([q(50, 68), q(46, 76), q(54, 76)], steel, 2)
        p.dot(40, 55, 1.6, PARCHMENT)
        p.dot(60, 55, 1.6, PARCHMENT)
    elif index == 5:  # bear
        p.circle(50, 52, 24, gold, 3)
        p.circle(30, 30, 10, gold, 2.6)
        p.circle(70, 30, 10, gold, 2.6)
        p.arc(50, 62, 11, 20, 160, steel, 2.4)
        p.dot(42, 48, 1.8, PARCHMENT)
        p.dot(58, 48, 1.8, PARCHMENT)
        p.line([q(50, 58), q(46, 63), q(54, 63), q(50, 58)], steel, 1.8)
    elif index == 6:  # falcon
        p.line([q(8, 48), q(28, 36), q(44, 43), q(50, 30), q(56, 43),
                q(72, 36), q(92, 48), q(70, 52), q(56, 58), q(50, 88),
                q(44, 58), q(30, 52), q(8, 48)], gold, 2.8)
        p.line([q(50, 38), q(50, 62)], steel, 2)
        p.line([q(40, 54), q(34, 68)], steel, 2)
        p.line([q(60, 54), q(66, 68)], steel, 2)
        p.dot(50, 32, 1.5, PARCHMENT)
    elif index == 7:  # ram
        p.circle(50, 50, 17, gold, 3)
        spiral(p, 25, 46, 14, 4, 1.25, 0, gold, 3, 1)
        spiral(p, 75, 46, 14, 4, 1.25, 180, gold, 3, 1)
        p.line([q(50, 63), q(45, 74), q(55, 74), q(50, 63)], steel, 2)
        p.dot(43, 48, 1.6, PARCHMENT)
        p.dot(57, 48, 1.6, PARCHMENT)
    else:  # snowflake
        for i in range(6):
            a = math.radians(i * 60)
            end = q(50 + 34 * math.cos(a), 50 + 34 * math.sin(a))
            p.line([q(50, 50), end], gold, 3)
            for t in (22, 30):
                base = (50 + t * math.cos(a), 50 + t * math.sin(a))
                for da in (-32, 32):
                    b = math.radians(i * 60 + da)
                    p.line([(base[0] * u, base[1] * u),
                            ((base[0] + 8 * math.cos(b)) * u,
                             (base[1] + 8 * math.sin(b)) * u)], steel, 2)
        p.dot(50, 50, 2.4, PARCHMENT)
    return recenter(p.finish())


def real_filigree_fallback() -> Image.Image:
    """A correlated L-shaped knot; only used when the model source fails."""
    p = Pen(256, 256, scale=4)
    # long top and left arms
    p.line([(22, 34), (70, 25), (122, 33), (176, 24), (214, 36)], GOLD, 3)
    p.line([(34, 22), (25, 70), (33, 122), (24, 176), (36, 214)], GOLD, 3)
    # inner steel echo
    p.line([(48, 48), (104, 41), (160, 49), (204, 41)], STEEL_LT, 2)
    p.line([(48, 48), (41, 104), (49, 160), (41, 204)], STEEL_LT, 2)
    # corner knot
    p.circle(52, 52, 16, GOLD, 2.6)
    p.circle(52, 52, 8, STEEL_LT, 1.8)
    p.line([(42, 42), (62, 42), (62, 62), (42, 62), (42, 42)], BRONZE, 1.8)
    # dragon-tail curls at the four tips
    spiral(p, 226, 46, 14, 3, 1.15, 90, GOLD, 3, 1)
    spiral(p, 46, 226, 14, 3, 1.15, 0, GOLD, 3, 1)
    spiral(p, 160, 30, 10, 2, 0.9, 200, STEEL_LT, 2, 0.8)
    spiral(p, 30, 160, 10, 2, 0.9, 110, STEEL_LT, 2, 0.8)
    # small bosses
    for x, y in ((70, 25), (122, 33), (25, 70), (33, 122)):
        p.dot(x, y, 2.2, BRONZE)
    return normalize_square(p.finish(), 256, margin=0.02)


# --- model families --------------------------------------------------------


def hold_prompt(hold: str, motif: str) -> str:
    return (
        f"Original heraldic crest for the hold of {hold}: {motif}. "
        "One single centered emblem, engraved in muted bronze #c9a86a linework "
        "with steel #8b99a5 shading, etched metal, Old Norse and Skyrim-inspired "
        "but an original design that copies no existing game emblem. Transparent "
        "background, no background wash, no text, no letters, no runes, no "
        "banner, no frame, no border, no watermark, no checkerboard. Crisp "
        "silhouette, generous transparent margin, centered composition."
    )


FILIGREE_PROMPT = (
    "An original corner filigree flourish for a carved stone frame: Norse "
    "knotwork with one dragon-tail scroll, sweeping along the top edge and the "
    "left edge of the square, tendrils curling inward toward the centre. Etched "
    "muted bronze #c9a86a and steel #8b99a5 linework on a transparent background. "
    "One ornament only, no text, no runes, no border frame, no watermark, no "
    "checkerboard. The ornament occupies the top and left margins; the opposite "
    "corner stays transparent."
)

MODEL_HOLDS = {
    1: ("Whiterun", "a rearing horse"),
    2: ("Morthal", "a tall marsh reed with two seed heads rising from still water"),
    3: ("Falkreath", "a lone pine tree"),
    4: ("Solitude", "a wolf's head in profile"),
    5: ("Windhelm", "a bear's head facing forward"),
    6: ("Riften", "a stooping falcon with spread wings"),
    7: ("Markarth", "a ram's head with curved horns"),
    8: ("Winterhold", "a single six-armed snowflake"),
}


def model_source(key: str, prompt: str, aspect: str, refresh: bool,
                 allow_model: bool) -> Path | None:
    CACHE.mkdir(parents=True, exist_ok=True)
    path = CACHE / f"{key}.png"
    if path.exists() and not refresh:
        return path
    if not allow_model:
        return None
    if not os_environ_key():
        print(f"  model source {key}: no OPENROUTER_API_KEY, using fallback")
        return None
    cmd = [
        str(GENERATE), "--background", "transparent",
        "--aspect", aspect, "--resolution", "2K", prompt, str(path),
    ]
    try:
        run = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True,
                             timeout=300)
    except (OSError, subprocess.TimeoutExpired) as exc:
        print(f"  model source {key}: {exc}", file=sys.stderr)
        return None
    if run.returncode != 0 or not path.exists():
        tail = (run.stderr or run.stdout).strip().splitlines()[-1:]
        print(f"  model source {key}: generation failed {tail}", file=sys.stderr)
        return None
    print(f"  model source {key}: fetched")
    return path


def os_environ_key() -> bool:
    import os

    return bool(os.environ.get("OPENROUTER_API_KEY"))


def drop_specks(image: Image.Image, min_px: int = 12,
                threshold: int = 24) -> Image.Image:
    """Remove detached alpha islands left by a model's background grain."""
    alpha = image.getchannel("A")
    mask = alpha.point(lambda v: 255 if v >= threshold else 0)
    w, h = mask.size
    src = mask.load()
    seen = bytearray(w * h)
    remove: list[tuple[int, int]] = []
    for y in range(h):
        for x in range(w):
            idx = y * w + x
            if not src[x, y] or seen[idx]:
                continue
            stack = [(x, y)]
            seen[idx] = 1
            component: list[tuple[int, int]] = []
            while stack:
                cx, cy = stack.pop()
                component.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy),
                               (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and 0 <= ny < h:
                        ni = ny * w + nx
                        if src[nx, ny] and not seen[ni]:
                            seen[ni] = 1
                            stack.append((nx, ny))
            if len(component) < min_px:
                remove.extend(component)
    if remove:
        ap = alpha.load()
        for x, y in remove:
            ap[x, y] = 0
        image.putalpha(alpha)
    return image


def matte_model(path: Path, size: int, margin: float = 0.03) -> Image.Image | None:
    """Validate a transparent model render, clean specks, centre and resize."""
    try:
        source = Image.open(path)
    except OSError:
        return None
    if source.mode != "RGBA":
        return None
    alpha = source.getchannel("A")
    lo, hi = alpha.getextrema()
    if lo != 0 or hi == 0:
        return None
    coverage = sum(alpha.histogram()[1:]) / (source.width * source.height)
    if not 0.02 <= coverage <= 0.85:
        return None
    cleaned = alpha.filter(ImageFilter.MedianFilter(5))
    cleaned = cleaned.point(lambda v: 255 if v >= 80 else 0)
    source = source.copy()
    source.putalpha(cleaned)
    bbox = cleaned.getbbox()
    if bbox is None:
        return None
    out = normalize_square(source, size, margin=margin)
    return recenter(drop_specks(out, min_px=12))


# ---------------------------------------------------------------------------
# Pixel art


def pix_canvas(w: int, h: int) -> Image.Image:
    return Image.new("RGBA", (w, h), CLEAR)


def pix_line(d: ImageDraw.ImageDraw, points, fill, width: int = 1) -> None:
    d.line([(int(round(x)), int(round(y))) for x, y in points], fill=fill,
           width=width)


def pix_arc(d: ImageDraw.ImageDraw, cx: float, cy: float, r: float,
            a0: float, a1: float, fill, width: int = 1) -> None:
    n = max(8, int(abs(a1 - a0) / 3))
    pts = [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
            cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n)))
           for i in range(n + 1)]
    for a, b in zip(pts, pts[1:]):
        pix_line(d, [a, b], fill, width)


def pix_disc_mask(w: int, h: int, cx: float, cy: float, r: float) -> Image.Image:
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    return mask


def pix_outline_mask(mask: Image.Image, width: int = 1) -> Image.Image:
    """Opaque pixels within `width` of the mask edge (no AA, no morphology lib)."""
    w, h = mask.size
    src = mask.load()
    out = Image.new("L", (w, h), 0)
    dst = out.load()
    for y in range(h):
        for x in range(w):
            if not src[x, y]:
                continue
            edge = False
            for dy in range(-width, width + 1):
                for dx in range(-width, width + 1):
                    nx, ny = x + dx, y + dy
                    if nx < 0 or ny < 0 or nx >= w or ny >= h or not src[nx, ny]:
                        edge = True
                        break
                if edge:
                    break
            if edge:
                dst[x, y] = 255
    return out


def pix_cloud_mask(lift: int = 0) -> Image.Image:
    mask = Image.new("L", (48, 48), 0)
    d = ImageDraw.Draw(mask)
    for cx, cy, r in ((16, 28 - lift, 7), (25, 25 - lift, 9), (34, 28 - lift, 7)):
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    d.rectangle([16, 26 - lift, 34, 33 - lift], fill=255)
    return mask


def pix_weather(kind: str) -> Image.Image:
    im = pix_canvas(48, 48)
    d = ImageDraw.Draw(im)
    if kind == "clear":
        pix_arc(d, 24, 24, 8, 0, 360, PGOLD, 2)
        for i in range(8):
            a = math.radians(i * 45 + 22.5)
            pix_line(d, [(24 + 12 * math.cos(a), 24 + 12 * math.sin(a)),
                         (24 + 18 * math.cos(a), 24 + 18 * math.sin(a))],
                     PGOLD, 2)
    elif kind in ("cloud", "rain", "snow"):
        lift = 5 if kind != "cloud" else 0
        mask = pix_cloud_mask(lift)
        outline = pix_outline_mask(mask, 1)
        im.paste(rgba_solid((48, 48), PD), (0, 0), mask)
        im.paste(rgba_solid((48, 48), PGOLD), (0, 0), outline)
        if kind == "rain":
            for x in (18, 24, 30):
                pix_line(d, [(x + 2, 35), (x - 2, 42)], PGOLD, 2)
        elif kind == "snow":
            for cx, cy in ((17, 38), (24, 41), (31, 38)):
                pix_line(d, [(cx - 3, cy), (cx + 3, cy)], PGOLD, 1)
                pix_line(d, [(cx, cy - 3), (cx, cy + 3)], PGOLD, 1)
                pix_line(d, [(cx - 2, cy - 2), (cx + 2, cy + 2)], PGOLD, 1)
                pix_line(d, [(cx - 2, cy + 2), (cx + 2, cy - 2)], PGOLD, 1)
    elif kind == "fog":
        for y, xs in ((16, (10, 20, 30, 38)), (24, (8, 18, 28, 40)),
                      (32, (11, 21, 31, 37)), (40, (9, 19, 29, 39))):
            # alternating 1px dashes: a hard pixel fog bank
            for i, x in enumerate(xs):
                if i % 2 == 0:
                    pix_line(d, [(x, y), (x + 6, y)], PGOLD, 2)
                else:
                    pix_line(d, [(x, y), (x + 5, y)], PSTL, 2)
    else:
        raise ValueError(kind)
    return recenter(im)


def pix_scan(size: int = 48) -> Image.Image:
    im = pix_canvas(size, size)
    d = ImageDraw.Draw(im)
    c = size / 2
    cy = c + size * 0.10
    pix_arc(d, c, cy, size * 0.16, 208, 332, PSTL, 1)
    pix_arc(d, c, cy, size * 0.31, 208, 332, PGOLD, 1)
    a = math.radians(-38)
    pix_line(d, [(c, cy), (c + size * 0.36 * math.cos(a),
                           cy + size * 0.36 * math.sin(a))], PGOLD, 1)
    r = max(1, round(size * 0.045))
    d.rectangle([round(c) - r, round(cy) - r, round(c) + r, round(cy) + r],
                fill=PGOLD)
    return recenter(im)


def pix_wifi(off: bool = False, size: int = 48) -> Image.Image:
    im = pix_canvas(size, size)
    d = ImageDraw.Draw(im)
    sc = size / 48
    width = max(1, round(2 * sc))
    cx, cy = 24 * sc, 39 * sc
    colours = (PSTL, PSTL, PSTL) if off else (PGOLD, PSTL, PGOLD)
    for r, colour in zip((7 * sc, 13 * sc, 19 * sc), colours):
        pix_arc(d, cx, cy, r, 212, 328, colour, width)
    d.rectangle([round(23 * sc), round(38 * sc), round(25 * sc),
                 round(40 * sc)], fill=PGOLD if not off else PSTL)
    if off:
        pix_line(d, [(13 * sc, 13 * sc), (36 * sc, 37 * sc)], PGOLD, width)
    return recenter(im)


def pix_bluetooth(off: bool = False, size: int = 48) -> Image.Image:
    im = pix_canvas(size, size)
    d = ImageDraw.Draw(im)
    sc = size / 48
    width = max(1, round(2 * sc))
    colour = PSTL if off else PGOLD
    pix_line(d, [(x * sc, y * sc) for x, y in
                 ((24, 8), (34, 17), (14, 31), (14, 17), (34, 31),
                  (24, 40), (24, 8))], colour, width)
    if off:
        pix_line(d, [(13 * sc, 13 * sc), (36 * sc, 37 * sc)], PGOLD, width)
    return recenter(im)


def pix_power(size: int = 48) -> Image.Image:
    im = pix_canvas(size, size)
    d = ImageDraw.Draw(im)
    sc = size / 48
    width = max(1, round(2 * sc))
    pix_arc(d, 24 * sc, 26 * sc, 14 * sc, -55, 235, PGOLD, width)
    pix_line(d, [(24 * sc, 7 * sc), (24 * sc, 24 * sc)], PGOLD, width)
    return recenter(im)


def pix_mic(muted: bool = False, size: int = 48) -> Image.Image:
    im = pix_canvas(size, size)
    d = ImageDraw.Draw(im)
    sc = size / 48
    width = max(1, round(2 * sc))
    main = PSTL if muted else PGOLD
    # capsule (hard pixel outline)
    d.rectangle([round(20 * sc), round(8 * sc), round(28 * sc),
                 round(26 * sc)], outline=main, width=width)
    for y in (13, 17, 21):
        pix_line(d, [(22 * sc, y * sc), (26 * sc, y * sc)], PST, 1)
    pix_arc(d, 24 * sc, 20 * sc, 12 * sc, 15, 165, main, width)
    pix_line(d, [(24 * sc, 31 * sc), (24 * sc, 38 * sc)], main, width)
    pix_line(d, [(17 * sc, 40 * sc), (31 * sc, 40 * sc)], PSTL, width)
    if muted:
        pix_line(d, [(14 * sc, 12 * sc), (35 * sc, 37 * sc)], PGOLD, width)
    return recenter(im)


def pix_brightness(size: int = 48) -> Image.Image:
    im = pix_canvas(size, size)
    d = ImageDraw.Draw(im)
    sc = size / 48
    width = max(1, round(2 * sc))
    pix_arc(d, 24 * sc, 24 * sc, 8 * sc, 0, 360, PGOLD, width)
    for i in range(8):
        a = math.radians(i * 45)
        pix_line(d, [(24 * sc + 12 * sc * math.cos(a),
                      24 * sc + 12 * sc * math.sin(a)),
                     (24 * sc + 18 * sc * math.cos(a),
                      24 * sc + 18 * sc * math.sin(a))], PGOLD, width)
    d.rectangle([round(23 * sc), round(23 * sc), round(25 * sc),
                 round(25 * sc)], fill=PSTL)
    return recenter(im)


def pix_chevron() -> Image.Image:
    im = pix_canvas(24, 24)
    d = ImageDraw.Draw(im)
    pix_line(d, [(7, 9), (12, 15), (17, 9)], PGOLD, 2)
    return recenter(im)


def pix_moon(index: int) -> Image.Image:
    im = pix_canvas(48, 48)
    px = im.load()
    cx = cy = 24
    r = 20
    f = MOON_PHASES[index]
    waxing = index <= 4
    w = r * math.cos(math.pi * f) if f > 0 else r
    for y in range(48):
        for x in range(48):
            dx = x + 0.5 - cx
            dy = y + 0.5 - cy
            dist = math.hypot(dx, dy)
            if dist > r:
                continue
            if dist >= r - 1.7:
                px[x, y] = PBRONZE
                continue
            lit = False
            if f >= 1:
                lit = True
            elif f > 0:
                span = math.sqrt(max(0.0, 1 - (dy / r) ** 2))
                if waxing:
                    lit = dx >= w * span
                else:
                    lit = -dx >= w * span
            px[x, y] = PGOLD if lit else PD
    # top-left rim light in steel
    for t in range(190, 251, 4):
        a = math.radians(t)
        x = round(cx + (r - 1) * math.cos(a))
        y = round(cy + (r - 1) * math.sin(a))
        if 0 <= x < 48 and 0 <= y < 48:
            px[x, y] = PSTL
    return recenter(im)


def pix_constellation(kind: str) -> Image.Image:
    data = CONSTELLATIONS[kind]
    im = pix_canvas(256, 256)
    d = ImageDraw.Draw(im)
    m = 26
    span = 256 - 2 * m
    pts = {name: (m + x * span / 100, m + y * span / 100)
           for name, (x, y) in data["stars"].items()}
    for a, b in data["edges"]:
        pix_line(d, [pts[a], pts[b]], PSTL, 2)
    for x, y in pts.values():
        x, y = round(x), round(y)
        pix_line(d, [(x - 4, y), (x + 4, y)], PGOLD, 1)
        pix_line(d, [(x, y - 4), (x, y + 4)], PGOLD, 1)
        pix_line(d, [(x - 2, y - 2), (x + 2, y + 2)], PGOLD, 1)
        pix_line(d, [(x - 2, y + 2), (x + 2, y - 2)], PGOLD, 1)
        d.rectangle([x - 1, y - 1, x + 1, y + 1], fill=PPARCH)
    return recenter(im)


def pix_rule_ornament() -> Image.Image:
    im = pix_canvas(1200, 32)
    d = ImageDraw.Draw(im)
    d.rectangle([44, 15, 80, 16], fill=PSTL)
    d.rectangle([1120, 15, 1156, 16], fill=PSTL)
    d.rectangle([80, 15, 1120, 17], fill=PGOLD)
    for x, direction in ((80, 1), (1120, -1)):
        d.rectangle([x, 9, x + 1, 22], fill=PBRONZE)
        d.rectangle([x + direction * 8, 15, x + direction * 8 + 1, 17],
                    fill=PGOLD)
    diamond = [(600, 3), (618, 16), (600, 29), (582, 16)]
    d.polygon(diamond, outline=PBRONZE)
    d.polygon([(600, 8), (611, 16), (600, 24), (589, 16)], outline=PGOLD)
    d.rectangle([599, 15, 601, 17], fill=PPARCH)
    return recenter(im)


def pix_rule_thin() -> Image.Image:
    im = pix_canvas(1200, 8)
    d = ImageDraw.Draw(im)
    d.rectangle([48, 3, 1152, 4], fill=PBRONZE)
    d.rectangle([48, 2, 580, 3], fill=PSH)
    d.rectangle([620, 4, 1152, 5], fill=PSH)
    d.polygon([(600, 0), (606, 3), (600, 7), (594, 3)], outline=PGOLD)
    return recenter(im)


def pix_filigree() -> Image.Image:
    im = pix_canvas(96, 96)
    d = ImageDraw.Draw(im)
    # main L beams
    d.rectangle([8, 8, 88, 11], fill=PGOLD)
    d.rectangle([8, 8, 11, 88], fill=PGOLD)
    # inner return, stepped in one pixel
    d.rectangle([16, 16, 74, 18], fill=PBRONZE)
    d.rectangle([16, 16, 18, 74], fill=PBRONZE)
    d.rectangle([22, 22, 58, 24], fill=PSH)
    d.rectangle([22, 22, 24, 58], fill=PSH)
    # interlace waves along both arms
    for i in range(5):
        x = 26 + i * 10
        pix_line(d, [(x, 26), (x + 4, 31), (x + 8, 26)], PSTL, 2)
        y = 26 + i * 10
        pix_line(d, [(26, y), (31, y + 4), (26, y + 8)], PSTL, 2)
    # corner knot: stepped diamonds
    d.polygon([(32, 18), (44, 30), (32, 42), (20, 30)], outline=PGOLD)
    d.polygon([(32, 24), (38, 30), (32, 36), (26, 30)], outline=PBRONZE)
    d.rectangle([31, 29, 33, 31], fill=PPARCH)
    # spiral rosettes at the two free ends
    for cx, cy in ((82, 22), (22, 82)):
        pix_arc(d, cx, cy, 9, 0, 360, PGOLD, 2)
        pix_arc(d, cx, cy, 5, 0, 360, PSTL, 2)
        d.rectangle([cx - 1, cy - 1, cx + 1, cy + 1], fill=PPARCH)
    # outer corner notch and end studs
    d.polygon([(8, 8), (16, 8), (8, 16)], fill=PBRONZE)
    for x, y in ((56, 9), (9, 56), (78, 9), (9, 78)):
        d.rectangle([x - 1, y - 1, x + 1, y + 1], fill=PPARCH)
    return recenter(im)


# ---------------------------------------------------------------------------
# Wordmarks


WORDMARK_TEXT = "SKYRIM RICE"


def gradient_rgba(size, top_left, bottom_right) -> Image.Image:
    small = Image.new("RGB", (64, 64))
    px = small.load()
    for y in range(64):
        for x in range(64):
            t = (x + y) / 126
            px[x, y] = tuple(
                round(top_left[i] + (bottom_right[i] - top_left[i]) * t)
                for i in range(3)
            )
    return small.resize(size, Image.Resampling.BILINEAR).convert("RGBA")


def real_wordmark() -> Image.Image:
    """Cinzel typeset: spelling is guaranteed by WORDMARK_TEXT, not a model."""
    p = Pen(1200, 260, scale=2)
    font = ImageFont.truetype(str(FONTS / "Cinzel[wght].ttf"), 232)
    try:
        font.set_variation_by_axes([700])
    except (OSError, ValueError):
        pass
    tracking = 14
    widths = [font.getlength(c) for c in WORDMARK_TEXT]
    total = sum(widths) + tracking * (len(WORDMARK_TEXT) - 1)
    x = (p.im.width - total) / 2
    top = font.getbbox(WORDMARK_TEXT)[1]
    y = 82 - top
    mask = Image.new("L", p.im.size, 0)
    md = ImageDraw.Draw(mask)
    for char, advance in zip(WORDMARK_TEXT, widths):
        md.text((x, y), char, font=font, fill=255)
        x += advance + tracking

    shadow = ImageChops.offset(mask, 3, 4)
    p.im.paste(rgba_solid(p.im.size, (5, 8, 12, 190)), (0, 0), shadow)
    ink = gradient_rgba(p.im.size, (232, 209, 156), (150, 120, 70))
    p.im.paste(ink, (0, 0), mask)

    # thin rune/knot underline
    p.line([(220, 160), (560, 158), (600, 162), (640, 158), (980, 160)],
           GOLD, 1.6, bevel=False)
    p.line([(600, 148), (616, 160), (600, 172), (584, 160), (600, 148)],
           BRONZE, 1.4, bevel=False)
    for dx in (-56, 56):
        p.line([(600 + dx, 160), (600 + dx + 18, 160)], STEEL_LT, 1.2,
               bevel=False)
        p.line([(600 + dx + 10, 152), (600 + dx + 10, 168)], STEEL_LT, 1.2,
               bevel=False)
    for x0 in (300, 872):
        p.line([(x0, 153), (x0 + 16, 159), (x0, 165), (x0 + 16, 171)],
               GOLD, 1.2, bevel=False)
    return recenter(p.finish())


def pixel_wordmark() -> Image.Image:
    im = pix_canvas(600, 140)
    font = ImageFont.truetype(str(FONTS / "Silkscreen-Regular.ttf"), 72)
    mask = Image.new("L", (600, 140), 0)
    md = ImageDraw.Draw(mask)
    width = round(font.getlength(WORDMARK_TEXT))
    bbox = font.getbbox(WORDMARK_TEXT)
    x = (600 - width) // 2
    y = 22 - bbox[1]
    md.text((x, y), WORDMARK_TEXT, font=font, fill=255)
    mask = mask.point(lambda v: 255 if v >= 128 else 0)
    # hard 1px steel shadow
    im.paste(rgba_solid((600, 140), PSH), (0, 0), ImageChops.offset(mask, 1, 2))
    im.paste(rgba_solid((600, 140), PGOLD), (0, 0), mask)
    d = ImageDraw.Draw(im)
    d.rectangle([60, 102, 540, 103], fill=PBRONZE)
    d.rectangle([60, 104, 540, 105], fill=PSH)
    d.polygon([(300, 94), (312, 103), (300, 112), (288, 103)], fill=PGOLD)
    d.rectangle([298, 101, 302, 105], fill=PPARCH)
    for x0 in (150, 450):
        d.line([(x0, 97), (x0 + 10, 103), (x0, 109), (x0 + 10, 115)],
               fill=PGOLD, width=1)
    return recenter(im)


# ---------------------------------------------------------------------------
# Pixel twins of the model holds


HOLD_PIXEL_NAMES = (
    "ink", "night", "deep_water", "slate", "slate_light", "steel_shadow",
    "steel", "steel_light", "bone", "parchment", "bronze", "gold",
)
HOLD_PIXEL_RGBA = [PIXEL[name] for name in HOLD_PIXEL_NAMES]
HOLD_PIXEL_RGB = [colour[:3] for colour in HOLD_PIXEL_RGBA]


def nearest_palette(colour, palette_rgb) -> tuple[int, int, int, int]:
    r, g, b = colour[:3]
    best = palette_rgb[0]
    bestd = 1 << 30
    for candidate in palette_rgb:
        d = (r - candidate[0]) ** 2 + (g - candidate[1]) ** 2 + \
            (b - candidate[2]) ** 2
        if d < bestd:
            bestd = d
            best = candidate
    return best + (255,)


def pixel_hold_from(image: Image.Image) -> Image.Image:
    bbox = content_bbox(image)
    if bbox is None:
        raise ValueError("empty hold")
    content = image.crop(bbox)
    side = max(content.size)
    square = Image.new("RGBA", (side, side), CLEAR)
    square.alpha_composite(
        content, ((side - content.width) // 2, (side - content.height) // 2)
    )
    small = square.resize((96, 96), Image.Resampling.LANCZOS)
    small = small.filter(ImageFilter.MedianFilter(5))
    alpha = small.getchannel("A").point(lambda v: 255 if v >= 110 else 0)
    small.putalpha(alpha)
    px = small.load()
    for y in range(96):
        for x in range(96):
            r, g, b, a = px[x, y]
            if a == 0:
                px[x, y] = CLEAR
            else:
                px[x, y] = nearest_palette((r, g, b), HOLD_PIXEL_RGB)
    return recenter(small)


# ---------------------------------------------------------------------------
# Build orchestration


def save_entry(directory: Path, entries: list[dict], family: str, name: str,
               image: Image.Image, provenance: str, note: str) -> None:
    directory.mkdir(parents=True, exist_ok=True)
    filename = name if name.endswith(".png") else f"{name}.png"
    path = directory / filename
    image.save(path, optimize=True)
    entries.append({
        "family": family,
        "file": filename,
        "width": image.width,
        "height": image.height,
        "provenance": provenance,
        "note": note,
    })


def build_realistic(want, allow_model: bool, refresh: bool) -> list[dict]:
    entries: list[dict] = []
    decode = {
        "scan-48": real_scan,
        "wifi-48": lambda: real_wifi(False),
        "wifi-off-48": lambda: real_wifi(True),
        "bluetooth-48": lambda: real_bluetooth(False),
        "bluetooth-off-48": lambda: real_bluetooth(True),
        "power-48": real_power,
        "mic-48": lambda: real_mic(False),
        "mic-muted-48": lambda: real_mic(True),
        "brightness-48": real_brightness,
        "chevron-24": real_chevron,
        "scan-24": lambda: real_scan(24),
        "wifi-24": lambda: real_wifi(False, 24),
        "wifi-off-24": lambda: real_wifi(True, 24),
        "bluetooth-24": lambda: real_bluetooth(False, 24),
        "bluetooth-off-24": lambda: real_bluetooth(True, 24),
        "power-24": lambda: real_power(24),
        "mic-24": lambda: real_mic(False, 24),
        "mic-muted-24": lambda: real_mic(True, 24),
        "brightness-24": lambda: real_brightness(24),
    }
    if want("icon"):
        for name in ICON_NAMES_48 + ICON_NAMES_24:
            save_entry(REAL_DIR, entries, "icon", name, decode[name](),
                       "procedural",
                       "supersampled etched bronze/steel line art, LANCZOS "
                       "reduction")
    if want("filigree"):
        source = model_source("filigree", FILIGREE_PROMPT, "1:1", refresh,
                              allow_model)
        art = matte_model(source, 256, margin=0.02) if source else None
        if art is None:
            art = real_filigree_fallback()
            prov, note = "procedural", "model source unavailable; procedural knot"
        else:
            prov, note = "nano-banana", "one corner source, alpha-matted, mirrored/rotated"
        for name, op in (
            ("filigree-nw.png", None),
            ("filigree-ne.png", Image.Transpose.FLIP_LEFT_RIGHT),
            ("filigree-sw.png", Image.Transpose.FLIP_TOP_BOTTOM),
            ("filigree-se.png", Image.Transpose.ROTATE_180),
        ):
            image = art.copy() if op is None else art.transpose(op)
            save_entry(REAL_DIR, entries, "filigree", name, image, prov, note)
    if want("rule"):
        save_entry(REAL_DIR, entries, "rule", "rule-ornament.png",
                   real_rule_ornament(), "procedural",
                   "1200x32 bronze rule with knot boss, 4x drawn")
        save_entry(REAL_DIR, entries, "rule", "rule-thin.png",
                   real_rule_thin(), "procedural",
                   "1200x8 hairline with central diamond")
    if want("hold"):
        for index in range(1, 9):
            hold, motif = MODEL_HOLDS[index]
            source = model_source(f"hold-{index}", hold_prompt(hold, motif),
                                  "1:1", refresh, allow_model)
            image = matte_model(source, 512, margin=0.03) if source else None
            if image is None:
                image = real_hold_fallback(index)
                prov = "procedural"
                note = f"fallback: {HOLD_MOTIFS[index]}"
            else:
                prov = "nano-banana"
                note = f"{hold}: {motif}, alpha-matted from 2K source"
            save_entry(REAL_DIR, entries, "hold", f"hold-{index}.png", image,
                       prov, note)
    if want("wordmark"):
        save_entry(REAL_DIR, entries, "wordmark", "wordmark.png",
                   real_wordmark(), "procedural",
                   "typeset in Cinzel 700 with a rune/knot underline; model "
                   "text was not used so the spelling is exact")
    if want("constellation"):
        for kind in ("mage", "warrior", "thief"):
            save_entry(REAL_DIR, entries, "constellation",
                       f"constellation-{kind}.png", real_constellation(kind),
                       "procedural",
                       "parchment star-lines with bronze stars, 4x lines")
    if want("weather"):
        for kind in ("clear", "cloud", "rain", "snow", "fog"):
            save_entry(REAL_DIR, entries, "weather", f"weather-{kind}.png",
                       real_weather(kind), "procedural",
                       "etched bronze glyph, 4x drawn")
    if want("moon"):
        for index in range(8):
            save_entry(REAL_DIR, entries, "moon", f"moon-{index}.png",
                       real_moon(index), "procedural",
                       "steel disc, bronze rim, lit-phase mask")
    return entries


def ensure_real_hold(index: int, allow_model: bool, refresh: bool) -> Image.Image:
    existing = REAL_DIR / f"hold-{index}.png"
    if existing.exists() and not refresh:
        with Image.open(existing) as im:
            return im.convert("RGBA").copy()
    hold, motif = MODEL_HOLDS[index]
    source = model_source(f"hold-{index}", hold_prompt(hold, motif), "1:1",
                          refresh, allow_model)
    image = matte_model(source, 512, margin=0.03) if source else None
    if image is None:
        return real_hold_fallback(index)
    return image


def build_pixel(want, allow_model: bool, refresh: bool) -> list[dict]:
    entries: list[dict] = []
    decode = {
        "scan-48": lambda: pix_scan(48),
        "scan-24": lambda: pix_scan(24),
        "wifi-48": lambda: pix_wifi(False),
        "wifi-off-48": lambda: pix_wifi(True),
        "bluetooth-48": lambda: pix_bluetooth(False),
        "bluetooth-off-48": lambda: pix_bluetooth(True),
        "power-48": pix_power,
        "mic-48": lambda: pix_mic(False),
        "mic-muted-48": lambda: pix_mic(True),
        "brightness-48": pix_brightness,
        "chevron-24": pix_chevron,
        "scan-24": lambda: pix_scan(24),
        "wifi-24": lambda: pix_wifi(False, 24),
        "wifi-off-24": lambda: pix_wifi(True, 24),
        "bluetooth-24": lambda: pix_bluetooth(False, 24),
        "bluetooth-off-24": lambda: pix_bluetooth(True, 24),
        "power-24": lambda: pix_power(24),
        "mic-24": lambda: pix_mic(False, 24),
        "mic-muted-24": lambda: pix_mic(True, 24),
        "brightness-24": lambda: pix_brightness(24),
    }
    if want("icon"):
        for name in ICON_NAMES_48 + ICON_NAMES_24:
            save_entry(PIXEL_DIR, entries, "icon", name, decode[name](),
                       "procedural",
                       "16-colour palette, hard 24/48px grid, no anti-aliasing")
    if want("filigree"):
        art = pix_filigree()
        for name, op in (
            ("filigree-nw.png", None),
            ("filigree-ne.png", Image.Transpose.FLIP_LEFT_RIGHT),
            ("filigree-sw.png", Image.Transpose.FLIP_TOP_BOTTOM),
            ("filigree-se.png", Image.Transpose.ROTATE_180),
        ):
            image = art.copy() if op is None else art.transpose(op)
            save_entry(PIXEL_DIR, entries, "filigree", name, image,
                       "procedural",
                       "hard-edged L knot, mirrored from one corner")
    if want("rule"):
        save_entry(PIXEL_DIR, entries, "rule", "rule-ornament.png",
                   pix_rule_ornament(), "procedural",
                   "2px bronze rule, 1px grid")
        save_entry(PIXEL_DIR, entries, "rule", "rule-thin.png",
                   pix_rule_thin(), "procedural",
                   "1px hairline with central diamond")
    if want("hold"):
        for index in range(1, 9):
            source = ensure_real_hold(index, allow_model, refresh)
            image = pixel_hold_from(source)
            save_entry(PIXEL_DIR, entries, "hold", f"hold-{index}.png", image,
                       "procedural",
                       f"12-colour subset of the theme palette, quantised twin of realistic hold {index}")
    if want("wordmark"):
        save_entry(PIXEL_DIR, entries, "wordmark", "wordmark.png",
                   pixel_wordmark(), "procedural",
                   "Silkscreen typeset, thresholded to hard pixels")
    if want("constellation"):
        for kind in ("mage", "warrior", "thief"):
            save_entry(PIXEL_DIR, entries, "constellation",
                       f"constellation-{kind}.png", pix_constellation(kind),
                       "procedural", "1px steel star-lines, bronze stars")
    if want("weather"):
        for kind in ("clear", "cloud", "rain", "snow", "fog"):
            save_entry(PIXEL_DIR, entries, "weather", f"weather-{kind}.png",
                       pix_weather(kind), "procedural",
                       "16-colour palette, 1px grid")
    if want("moon"):
        for index in range(8):
            save_entry(PIXEL_DIR, entries, "moon", f"moon-{index}.png",
                       pix_moon(index), "procedural",
                       "16-colour steel disc, bronze rim, hard phase mask")
    return entries


def write_manifest(directory: Path, entries: list[dict],
                   merge: bool = False) -> None:
    directory.mkdir(parents=True, exist_ok=True)
    if merge and (directory / "manifest.json").exists():
        old = json.loads(
            (directory / "manifest.json").read_text(encoding="utf-8")
        )
        fresh = {entry["file"] for entry in entries}
        merged = [entry for entry in old if entry["file"] not in fresh]
        merged.extend(entries)
        entries = merged
    with (directory / "manifest.json").open("w", encoding="utf-8") as fh:
        json.dump(entries, fh, indent=2)
        fh.write("\n")


FAMILIES = ("icon", "filigree", "rule", "hold", "wordmark", "constellation",
            "weather", "moon")


# ---------------------------------------------------------------------------
# Verification


def verify_theme(directory: Path, label: str) -> list[str]:
    failures: list[str] = []
    manifest_path = directory / "manifest.json"
    if not manifest_path.exists():
        return [f"{label}: missing manifest.json"]
    entries = json.loads(manifest_path.read_text(encoding="utf-8"))
    expected = {entry["file"] for entry in entries}
    on_disk = {p.name for p in directory.iterdir()}
    allowed = expected | {"manifest.json"}
    extra = sorted(on_disk - allowed)
    if extra:
        failures.append(f"{label}: extra files on disk: {', '.join(extra)}")
    if len(entries) != len(expected):
        failures.append(f"{label}: duplicate manifest entries")
    print(f"\n{label} — {len(entries)} files")
    print(f"  {'file':26} {'size':10} {'provenance':12} {'bbox':22} cover")
    for entry in entries:
        path = directory / entry["file"]
        if not path.exists():
            failures.append(f"{label}/{entry['file']}: missing")
            continue
        with Image.open(path) as im:
            if im.mode != "RGBA":
                failures.append(f"{label}/{entry['file']}: mode {im.mode}")
                continue
            if (im.width, im.height) != (entry["width"], entry["height"]):
                failures.append(
                    f"{label}/{entry['file']}: {im.width}x{im.height} != "
                    f"{entry['width']}x{entry['height']}"
                )
            alpha = im.getchannel("A")
            bbox = alpha.getbbox()
            if bbox is None:
                failures.append(f"{label}/{entry['file']}: empty alpha")
                continue
            ink = sum(alpha.histogram()[1:]) / (im.width * im.height)
            if not 0.01 < ink < 0.90:
                failures.append(f"{label}/{entry['file']}: coverage {ink:.2%}")
            cx = (bbox[0] + bbox[2]) / 2
            cy = (bbox[1] + bbox[3]) / 2
            dx = abs(cx - im.width / 2) / im.width
            dy = abs(cy - im.height / 2) / im.height
            if dx > 0.12 or dy > 0.12:
                failures.append(
                    f"{label}/{entry['file']}: bbox off centre "
                    f"({dx:.1%},{dy:.1%})"
                )
            print(
                f"  {entry['file']:26} {im.width}x{im.height:<6} "
                f"{entry['provenance']:12} "
                f"{bbox[0]},{bbox[1]},{bbox[2]},{bbox[3]}".ljust(70)
                + f" {ink:6.2%}"
            )
    return failures


# ---------------------------------------------------------------------------
# Entry point


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--only", choices=("realistic", "pixel"),
                        help="build one theme only")
    parser.add_argument("--family", choices=FAMILIES, action="append",
                        help="build one family (repeatable)")
    parser.add_argument("--refresh-model", action="store_true",
                        help="re-fetch Nano Banana sources instead of using the cache")
    parser.add_argument("--no-model", action="store_true",
                        help="force procedural art for every family")
    parser.add_argument("--verify", action="store_true",
                        help="verify existing files and manifests without generating")
    args = parser.parse_args(argv)

    families = args.family or list(FAMILIES)
    want = lambda family: family in families
    allow_model = not args.no_model

    if not args.verify:
        if args.only in (None, "realistic"):
            entries = build_realistic(want, allow_model, args.refresh_model)
            write_manifest(REAL_DIR, entries, merge=bool(args.family))
        if args.only in (None, "pixel"):
            entries = build_pixel(want, allow_model, args.refresh_model)
            write_manifest(PIXEL_DIR, entries, merge=bool(args.family))

    failures: list[str] = []
    themes = []
    if args.only in (None, "realistic"):
        themes.append((REAL_DIR, "realistic"))
    if args.only in (None, "pixel"):
        themes.append((PIXEL_DIR, "pixel"))
    for directory, label in themes:
        failures.extend(verify_theme(directory, label))

    if failures:
        print("\nFAILURES")
        for failure in failures:
            print(f"  - {failure}")
        return 1
    print("\nall contracted files verified (RGBA, dimensions, centred bbox, "
          "1-90% ink)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
