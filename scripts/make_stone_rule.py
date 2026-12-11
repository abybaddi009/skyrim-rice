#!/usr/bin/env python3
"""Cut the bar's 1px stone rule and the notification edge tile from the frame.

The visible inner lip of grand-frame.png sits around row 170; the middle
x=700..1350 avoids the carved corner arcs. The 1920 px strip becomes the
bar's bottom rule; the 64 px tile gives swaync a 1px stone border.
"""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
FRAME = ROOT / "themes/realistic/assets/chrome/grand-frame.png"
BAR = ROOT / "themes/realistic/.config/waybar/stone-rule.png"
SWAYNC = ROOT / "themes/realistic/.config/swaync/stone-edge.png"
WIDTH = 1920


def main() -> None:
    with Image.open(FRAME) as source:
        image = source.convert("RGB")
        row = image.crop((700, 170, 1350, 171))
        rule = row.resize((WIDTH, 1), Image.Resampling.LANCZOS)

        edge = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        top = rule.resize((64, 1), Image.Resampling.LANCZOS)
        left = image.crop((700, 150, 701, 210))
        right = image.crop((1349, 150, 1350, 210))
        edge.paste(top, (0, 0))
        edge.paste(top, (0, 63))
        edge.paste(left, (0, 1))
        edge.paste(right, (63, 1))

    BAR.parent.mkdir(parents=True, exist_ok=True)
    rule.save(BAR, optimize=True)
    print(f"wrote {BAR.relative_to(ROOT)} ({rule.width}x{rule.height})")

    SWAYNC.parent.mkdir(parents=True, exist_ok=True)
    edge.save(SWAYNC, optimize=True)
    print(f"wrote {SWAYNC.relative_to(ROOT)} ({edge.width}x{edge.height})")


if __name__ == "__main__":
    main()
