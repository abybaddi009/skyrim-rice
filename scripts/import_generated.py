#!/usr/bin/env python3
"""Import externally generated art into the rice's asset contract.

The PNGs in ``generated/`` are the source; the paths below are the ones the
compositor, bar, lock screen and installer read.  Wallpapers are matched by
keywords in the filename, then any leftovers fill the remaining holds in
sorted order.  Everything is cover-fitted to 2560x1440, so a square hero
image crops instead of stretching.
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageOps

from make_lock_art import build_composite

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "generated"
WALLPAPERS = ROOT / "themes" / "realistic" / "assets" / "wallpapers"
LOCK = ROOT / "themes" / "realistic" / "assets" / "lock" / "wordwall.png"
SIZE = (2560, 1440)

# (output, filename keywords) - order is workspace order.
HOLDS = [
    ("tundra.png", ("tundra", "frozen", "snow")),
    ("marsh.png", ("marsh", "swamp", "morthal")),
    ("pine.png", ("pine", "forest", "falkreath")),
    ("coast.png", ("lighthouse", "coast", "sea", "solitude")),
    ("volcanic.png", ("volcanic", "volcano", "ash", "windhelm")),
    ("autumn.png", ("autumn", "lake", "riften")),
    ("stone.png", ("canyon", "stone", "markarth")),
    ("glacier.png", ("glacier", "ice", "winterhold")),
]


def cover(path: Path, size: tuple[int, int] = SIZE) -> Image.Image:
    with Image.open(path) as image:
        return ImageOps.fit(image.convert("RGBA"), size, method=Image.Resampling.LANCZOS)


def is_lock(path: Path) -> bool:
    if any(word in path.name.lower() for word in ("lock", "rune", "overlay")):
        return True
    with Image.open(path) as image:
        return "A" in image.getbands() and image.getchannel("A").getextrema()[0] < 250


def main() -> None:
    WALLPAPERS.mkdir(parents=True, exist_ok=True)
    LOCK.parent.mkdir(parents=True, exist_ok=True)

    sources = sorted(SOURCE.glob("*.png"))
    locks = [p for p in sources if is_lock(p)]
    if len(locks) != 1:
        raise SystemExit(f"expected one lock overlay in {SOURCE}, found {[p.name for p in locks]}")
    lock_source = locks[0]
    desktops = [p for p in sources if p != lock_source]
    if len(desktops) < len(HOLDS):
        raise SystemExit(f"expected {len(HOLDS)} desktop images in {SOURCE}, found {len(desktops)}")

    unused = set(desktops)
    for output_name, keywords in HOLDS:
        match = None
        for keyword in keywords:
            match = next((p for p in sorted(unused) if keyword in p.name.lower()), None)
            if match is not None:
                break
        if match is None:
            match = sorted(unused)[0]
        unused.remove(match)
        cover(match).convert("RGB").save(WALLPAPERS / output_name, optimize=True)
        print(f"{match.name} -> {output_name}")

    cover(lock_source).save(LOCK, optimize=True)
    print(f"{lock_source.name} -> {LOCK.relative_to(ROOT)}")
    for output_name, _ in HOLDS:
        scene = output_name.removesuffix(".png")
        build_composite(LOCK, WALLPAPERS / output_name, LOCK.parent / f"lock-{scene}.png")
    if unused:
        print(f"unused desktop images: {', '.join(p.name for p in sorted(unused))}")


if __name__ == "__main__":
    main()
