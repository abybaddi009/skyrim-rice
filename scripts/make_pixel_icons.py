#!/usr/bin/env python3
"""Generate the pixel theme's 16x16 tray icon overrides."""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "themes/pixel/.config/waybar/icons"
PALETTE = [
    (7, 11, 15), (10, 18, 24), (16, 28, 35), (26, 38, 48),
    (36, 54, 64), (47, 63, 74), (78, 98, 109), (139, 153, 165),
    (192, 199, 200), (230, 220, 203), (184, 151, 90), (201, 168, 106),
    (111, 208, 184), (62, 143, 138), (217, 142, 92), (138, 69, 42),
]
(
    INK, NIGHT, DEEP, SLATE, SLATE2, STEEL0, STEEL, STEEL_L,
    BONE, PARCH, BRONZE, GOLD, TEAL, TEAL2, EMBER, RUST,
) = PALETTE
TRANSPARENT = (0, 0, 0, 0)


def canvas():
    return Image.new("RGBA", (16, 16), TRANSPARENT)


def save(image, name):
    image.save(OUT / f"{name}.png", optimize=True)


def make_icons():
    # Removable media / udiskie.
    im = canvas()
    d = ImageDraw.Draw(im)
    d.rectangle((4, 3, 11, 13), fill=SLATE, outline=INK)
    d.rectangle((5, 4, 10, 12), fill=STEEL0)
    d.rectangle((6, 1, 9, 3), fill=GOLD, outline=INK)
    d.rectangle((6, 5, 9, 11), fill=TEAL)
    d.rectangle((7, 7, 8, 9), fill=GOLD)
    d.point((7, 7), fill=INK)
    d.point((8, 8), fill=INK)
    d.line((5, 4, 10, 4), fill=STEEL_L)
    d.line((5, 12, 10, 12), fill=SLATE2)
    save(im, "udiskie")

    # Game controller.
    im = canvas()
    d = ImageDraw.Draw(im)
    d.rectangle((3, 5, 12, 11), fill=SLATE, outline=INK)
    d.rectangle((2, 7, 4, 10), fill=SLATE, outline=INK)
    d.rectangle((11, 7, 13, 10), fill=SLATE, outline=INK)
    d.rectangle((5, 7, 6, 8), fill=GOLD)
    d.rectangle((6, 8, 7, 9), fill=GOLD)
    d.rectangle((10, 7, 11, 8), fill=TEAL)
    d.rectangle((11, 8, 12, 9), fill=EMBER)
    d.rectangle((5, 4, 10, 5), fill=STEEL0)
    d.rectangle((5, 11, 10, 12), fill=STEEL0)
    save(im, "steam")

    # Chat bubble.
    im = canvas()
    d = ImageDraw.Draw(im)
    d.rectangle((3, 4, 12, 10), fill=STEEL0, outline=INK)
    d.rectangle((4, 5, 11, 6), fill=SLATE)
    d.rectangle((5, 10, 9, 11), fill=STEEL0, outline=INK)
    d.rectangle((5, 11, 6, 12), fill=STEEL0)
    d.rectangle((6, 6, 7, 8), fill=TEAL)
    d.rectangle((9, 6, 10, 8), fill=TEAL)
    save(im, "discord")

    # Paper plane.
    im = canvas()
    d = ImageDraw.Draw(im)
    d.polygon([(2, 7), (13, 3), (9, 13), (7, 9), (2, 7)], fill=STEEL0, outline=INK)
    d.polygon([(7, 9), (13, 3), (9, 13)], fill=TEAL)
    d.line((7, 9, 13, 3), fill=GOLD)
    save(im, "telegram")

    # Spotify arcs.
    im = canvas()
    d = ImageDraw.Draw(im)
    d.rectangle((3, 3, 12, 12), fill=TEAL)
    d.rectangle((4, 4, 11, 11), fill=DEEP)
    d.arc((4, 6, 11, 10), 200, 340, fill=TEAL, width=1)
    d.arc((5, 8, 10, 11), 200, 340, fill=TEAL, width=1)
    d.line((5, 5, 10, 5), fill=GOLD)
    save(im, "spotify")

    # Bluetooth rune.
    im = canvas()
    d = ImageDraw.Draw(im)
    d.line((8, 2, 8, 13), fill=TEAL)
    d.line((8, 2, 12, 5), fill=TEAL)
    d.line((12, 5, 8, 8), fill=TEAL)
    d.line((8, 8, 12, 11), fill=TEAL)
    d.line((12, 11, 8, 14), fill=TEAL)
    d.line((5, 5, 8, 8), fill=TEAL)
    d.line((5, 11, 8, 8), fill=TEAL)
    save(im, "blueman")

    # Network bars.
    im = canvas()
    d = ImageDraw.Draw(im)
    for i, height in enumerate([4, 6, 8, 10]):
        x = 3 + i * 3
        d.rectangle((x, 14 - height, x + 1, 13), fill=GOLD if i == 3 else STEEL_L)
    d.line((2, 14, 13, 14), fill=STEEL0)
    save(im, "network")

    # Syncthing arrows.
    im = canvas()
    d = ImageDraw.Draw(im)
    d.line((3, 5, 11, 5), fill=TEAL)
    d.line((11, 5, 11, 8), fill=TEAL)
    d.polygon([(9, 3), (13, 5), (9, 7)], fill=TEAL)
    d.line((13, 11, 5, 11), fill=STEEL_L)
    d.line((5, 11, 5, 8), fill=STEEL_L)
    d.polygon([(7, 13), (3, 11), (7, 9)], fill=STEEL_L)
    save(im, "syncthing")

    # Open box.
    im = canvas()
    d = ImageDraw.Draw(im)
    d.polygon([(3, 5), (8, 3), (13, 5), (8, 7)], fill=STEEL0, outline=INK)
    d.polygon([(3, 5), (3, 11), (8, 13), (8, 7)], fill=SLATE, outline=INK)
    d.polygon([(13, 5), (13, 11), (8, 13), (8, 7)], fill=STEEL0, outline=INK)
    d.point((8, 9), fill=GOLD)
    d.point((8, 10), fill=GOLD)
    save(im, "dropbox")

    # Clipboard.
    im = canvas()
    d = ImageDraw.Draw(im)
    d.rectangle((4, 3, 12, 14), fill=STEEL0, outline=INK)
    d.rectangle((5, 4, 11, 13), fill=SLATE)
    d.rectangle((6, 2, 10, 4), fill=GOLD, outline=INK)
    d.line((6, 7, 10, 7), fill=TEAL)
    d.line((6, 9, 10, 9), fill=STEEL_L)
    d.line((6, 11, 9, 11), fill=STEEL_L)
    save(im, "copyq")

    # Generic satchel for opt-in fallbacks.
    im = canvas()
    d = ImageDraw.Draw(im)
    d.rectangle((3, 6, 12, 13), fill=STEEL0, outline=INK)
    d.rectangle((5, 4, 10, 6), fill=GOLD, outline=INK)
    d.rectangle((4, 8, 11, 12), fill=SLATE)
    d.line((5, 10, 10, 10), fill=GOLD)
    save(im, "satchel")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    make_icons()
    print(f"wrote {len(list(OUT.glob('*.png')))} icons to {OUT}")
