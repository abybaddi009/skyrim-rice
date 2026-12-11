#!/usr/bin/env python3
"""Generate the realistic theme's 16x16 tray icon overrides.

Bronze line art on a transparent ground, drawn at 6x and downsampled so
the 14px tray icons stay legible without looking like the pixel pass.
"""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "themes/realistic/.config/waybar/icons"
S = 6
W = 16 * S

BRONZE = (184, 151, 90, 255)
GOLD = (201, 168, 106, 255)
STEEL = (139, 153, 165, 255)
DIM = (95, 111, 122, 255)
SURFACE = (16, 28, 35, 255)
CLEAR = (0, 0, 0, 0)


def canvas():
    return Image.new("RGBA", (W, W), CLEAR)


def p(x, y):
    return (x * S, y * S)


def pts(*xy):
    return [p(x, y) for x, y in xy]


def box(x0, y0, x1, y1):
    return [x0 * S, y0 * S, x1 * S, y1 * S]


def line(d, xy, fill=BRONZE, width=7):
    d.line(pts(*xy), fill=fill, width=width, joint="curve")


def poly(d, xy, fill=SURFACE, outline=BRONZE, width=7):
    q = pts(*xy)
    d.polygon(q, fill=fill)
    d.line(q + [q[0]], fill=outline, width=width, joint="curve")


def circle(d, x0, y0, x1, y1, outline=BRONZE, width=7, fill=None):
    d.ellipse(box(x0, y0, x1, y1), outline=outline, width=width, fill=fill)


def arc(d, x0, y0, x1, y1, start, end, fill=BRONZE, width=5):
    d.arc(box(x0, y0, x1, y1), start, end, fill=fill, width=width)


def dot(d, x, y, r=0.9, fill=GOLD):
    d.ellipse(box(x - r, y - r, x + r, y + r), fill=fill)


def save(im, name):
    im.resize((16, 16), Image.LANCZOS).save(OUT / f"{name}.png", optimize=True)


def make_icons():
    # Compass / waystone for NetworkManager.
    im = canvas()
    d = ImageDraw.Draw(im)
    circle(d, 2.4, 2.4, 13.6, 13.6, BRONZE, 7)
    line(d, [(8, 0.9), (8, 2.6)], BRONZE, 5)
    line(d, [(8, 13.4), (8, 15.1)], BRONZE, 5)
    line(d, [(0.9, 8), (2.6, 8)], BRONZE, 5)
    line(d, [(13.4, 8), (15.1, 8)], BRONZE, 5)
    poly(d, [(8, 3.2), (10.4, 8), (8, 12.8), (5.6, 8)], fill=GOLD, outline=BRONZE, width=5)
    dot(d, 8, 8, 0.9, SURFACE)
    save(im, "network")

    # Bluetooth rune.
    im = canvas()
    d = ImageDraw.Draw(im)
    line(d, [(8, 1.2), (8, 14.8)], BRONZE, 7)
    line(d, [(8, 1.2), (12.2, 4.6), (8, 8), (12.2, 11.4), (8, 14.8)], BRONZE, 7)
    line(d, [(3.8, 4.6), (8, 8), (3.8, 11.4)], STEEL, 6)
    dot(d, 8, 8, 1.1, GOLD)
    save(im, "blueman")

    # Horn / speaker for volume applets.
    im = canvas()
    d = ImageDraw.Draw(im)
    poly(d, [(2.5, 6), (5.5, 6), (9.5, 3), (9.5, 13), (5.5, 10), (2.5, 10)], fill=SURFACE, outline=BRONZE, width=7)
    arc(d, 9, 4.5, 13, 11.5, -60, 60, GOLD, 5)
    arc(d, 10.5, 2.8, 15, 13.2, -45, 45, STEEL, 4)
    save(im, "volume")

    # Satchel for udiskie.
    im = canvas()
    d = ImageDraw.Draw(im)
    poly(d, [(3, 6.5), (13, 6.5), (13, 13), (3, 13)], fill=SURFACE, outline=BRONZE, width=7)
    line(d, [(3, 8.5), (13, 8.5)], BRONZE, 5)
    arc(d, 5.5, 2.5, 10.5, 8, 180, 360, BRONZE, 5)
    d.rectangle(box(7, 8.5, 9, 10.5), fill=GOLD)
    save(im, "udiskie")

    # Ship's wheel for Steam.
    im = canvas()
    d = ImageDraw.Draw(im)
    circle(d, 3, 3, 13, 13, BRONZE, 7)
    for x, y in ((8, 4.5), (8, 11.5), (4.5, 8), (11.5, 8), (5.5, 5.5), (10.5, 10.5), (10.5, 5.5), (5.5, 10.5)):
        line(d, [(8, 8), (x, y)], STEEL, 4)
    circle(d, 6.5, 6.5, 9.5, 9.5, GOLD, 4)
    save(im, "steam")

    # Speech bubble for Discord.
    im = canvas()
    d = ImageDraw.Draw(im)
    poly(d, [(3, 4), (13, 4), (13, 10), (8, 10), (5, 13), (5, 10), (3, 10)], fill=SURFACE, outline=BRONZE, width=6)
    for x in (6.4, 8, 9.6):
        dot(d, x, 7, 0.8, GOLD)
    save(im, "discord")

    # Paper plane for Telegram.
    im = canvas()
    d = ImageDraw.Draw(im)
    poly(d, [(2, 7), (14, 3), (9.5, 13.5), (7, 9)], fill=SURFACE, outline=BRONZE, width=6)
    line(d, [(7, 9), (14, 3)], GOLD, 5)
    line(d, [(7, 9), (9.5, 13.5)], STEEL, 4)
    save(im, "telegram")

    # Circular waves for Spotify.
    im = canvas()
    d = ImageDraw.Draw(im)
    circle(d, 3, 3, 13, 13, BRONZE, 7)
    arc(d, 4.5, 5, 11.5, 9, 200, 340, GOLD, 5)
    arc(d, 5.5, 7, 10.5, 11, 200, 340, STEEL, 4)
    arc(d, 6.5, 9, 9.5, 13, 200, 340, DIM, 3)
    save(im, "spotify")

    # Two arrows for Syncthing.
    im = canvas()
    d = ImageDraw.Draw(im)
    line(d, [(3, 5), (11, 5), (11, 8)], BRONZE, 6)
    poly(d, [(8.5, 3), (12.5, 5), (8.5, 7)], fill=GOLD, outline=GOLD, width=1)
    line(d, [(13, 11), (5, 11), (5, 8)], STEEL, 6)
    poly(d, [(7.5, 13), (3.5, 11), (7.5, 9)], fill=STEEL, outline=STEEL, width=1)
    save(im, "syncthing")

    # Isometric box for Dropbox.
    im = canvas()
    d = ImageDraw.Draw(im)
    poly(d, [(3, 5), (8, 3), (13, 5), (8, 7)], fill=SURFACE, outline=BRONZE, width=6)
    poly(d, [(3, 5), (3, 11), (8, 13), (8, 7)], fill=SURFACE, outline=BRONZE, width=6)
    poly(d, [(13, 5), (13, 11), (8, 13), (8, 7)], fill=SURFACE, outline=BRONZE, width=6)
    dot(d, 8, 8, 0.8, GOLD)
    save(im, "dropbox")

    # Clipboard for CopyQ.
    im = canvas()
    d = ImageDraw.Draw(im)
    poly(d, [(4, 3.5), (12, 3.5), (12, 14), (4, 14)], fill=SURFACE, outline=BRONZE, width=6)
    d.rectangle(box(6, 2, 10, 4), fill=GOLD, outline=BRONZE, width=2)
    line(d, [(6, 7), (10, 7)], GOLD, 4)
    line(d, [(6, 9), (10, 9)], STEEL, 4)
    line(d, [(6, 11), (9, 11)], STEEL, 4)
    save(im, "copyq")

    # Generic satchel for opt-in fallbacks.
    im = canvas()
    d = ImageDraw.Draw(im)
    poly(d, [(3, 6.5), (13, 6.5), (13, 13), (3, 13)], fill=SURFACE, outline=BRONZE, width=6)
    line(d, [(3, 8.5), (13, 8.5)], BRONZE, 5)
    arc(d, 5.5, 2.5, 10.5, 8, 180, 360, BRONZE, 5)
    save(im, "satchel")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    make_icons()
    print(f"wrote {len(list(OUT.glob('*.png')))} icons to {OUT}")
