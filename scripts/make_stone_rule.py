#!/usr/bin/env python3
"""Cut the bar's 1px stone rule and the notification/OSD stone edges from the frame.

The visible inner lip of grand-frame.png sits around row 170; the middle
x=700..1350 avoids the carved corner arcs. The 1920 px strip becomes the
bar's bottom rule; the 64 px tile gives notifications and the OSD their 1px stone border. Low and
critical urgency are colourised copies of the same lip.
"""
from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parent.parent
FRAME = ROOT / "themes/realistic/assets/chrome/grand-frame.png"
BAR = ROOT / "themes/realistic/assets/chrome/stone-rule.png"
SWAYNC = ROOT / "themes/realistic/assets/chrome/stone-edge.png"
SWAYNC_LOW = SWAYNC.with_name("stone-edge-low.png")
SWAYNC_CRITICAL = SWAYNC.with_name("stone-edge-critical.png")
WIDTH = 1920


def tint_edge(edge: Image.Image, dark: str, light: str) -> Image.Image:
    """Colorize the stone luminance while keeping the original alpha."""
    stone = ImageOps.colorize(edge.convert("L"), dark, light).convert("RGBA")
    stone.putalpha(edge.getchannel("A"))
    return stone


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
    edges = (
        (SWAYNC, edge),
        (SWAYNC_LOW, tint_edge(edge, "#060b16", "#6f93c4")),
        (SWAYNC_CRITICAL, tint_edge(edge, "#1e0a06", "#ec9260")),
    )
    for path, image in edges:
        image.save(path, optimize=True)
        print(f"wrote {path.relative_to(ROOT)} ({image.width}x{image.height})")


if __name__ == "__main__":
    main()
