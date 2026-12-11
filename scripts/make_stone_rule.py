#!/usr/bin/env python3
"""Cut the one-pixel stone rule for the bar from the generated chrome frame.

The visible inner lip of grand-frame.png sits around row 170; the middle
x=700..1350 avoids the carved corner arcs. Stretched to 1920 px, one row
becomes the bar's bottom rule.
"""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
FRAME = ROOT / "themes/realistic/assets/chrome/grand-frame.png"
OUT = ROOT / "themes/realistic/.config/waybar/stone-rule.png"
WIDTH = 1920


def main() -> None:
    with Image.open(FRAME) as image:
        row = image.convert("RGB").crop((700, 170, 1350, 171))
    rule = row.resize((WIDTH, 1), Image.Resampling.LANCZOS)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    rule.save(OUT, optimize=True)
    print(f"wrote {OUT.relative_to(ROOT)} ({rule.width}x{rule.height})")


if __name__ == "__main__":
    main()
