#!/usr/bin/env python3
"""Convert the CC BY Skyrim cursor set into Xcursor themes.

Source artwork: "Skyrim Cursors" by Sirea, published under Creative Commons
Attribution at https://www.rw-designer.com/cursor-set/skyrim. The original
.cur/.ani files live in assets/cursors/source/ and are copied through the
installer's attribution file.

The pixel pass quantises every frame to the 16-colour rice palette, thresholds
alpha, and uses nearest-neighbour upscaling. The realistic pass preserves the
source antialiasing and scales smoothly. Animated source cursors keep their
frames and timing; static source cursors stay static.

    python3 scripts/make_cursors.py
    python3 scripts/make_cursors.py --check
"""

from __future__ import annotations

import argparse
import io
import os
import shutil
import struct
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "assets" / "cursors" / "source"
SIZES = (24, 32, 48)
XCURSOR_IMAGE = 0xFFFD0002

# 16-colour palette, identical to scripts/make_pixel_art.py.
PALETTE = (
    (7, 11, 15), (10, 18, 24), (16, 28, 35), (26, 38, 48),
    (36, 54, 64), (47, 63, 74), (78, 98, 109), (139, 153, 165),
    (192, 199, 200), (230, 220, 203), (184, 151, 90), (201, 168, 106),
    (111, 208, 184), (62, 143, 138), (217, 142, 92), (138, 69, 42),
)

SOURCES: dict[str, list[str]] = {
    "normal": ["left_ptr", "default", "arrow", "top_left_arrow", "context-menu"],
    "help": ["question_arrow", "help"],
    "background": ["left_ptr_watch", "progress"],
    "busy": ["wait", "watch"],
    "precision": ["crosshair", "cross", "cell", "plus"],
    "text": ["text", "xterm", "vertical-text"],
    "hand": [
        "hand1", "hand2", "pointer", "openhand", "grabbing", "dnd-move",
        "dnd-copy", "dnd-none", "dnd-ask", "closedhand",
    ],
    "unav": ["not-allowed", "crossed_circle", "no-drop"],
    "vertical": ["sb_v_double_arrow", "ns-resize", "row-resize", "split_v"],
    "horizontal": [
        "sb_h_double_arrow", "ew-resize", "col-resize", "split_h",
        "sb_left_arrow", "sb_right_arrow",
    ],
    "resize1": [
        "top_left_corner", "nwse-resize", "fd_double_arrow",
        "bottom_right_corner",
    ],
    "resize2": [
        "top_right_corner", "nesw-resize", "bd_double_arrow",
        "bottom_left_corner",
    ],
    "move": ["move", "all-scroll", "all-resize"],
    "alter": ["copy"],
    "link": ["alias", "link"],
}

THEMES = {
    "pixel": {
        "name": "skyrim-pixel",
        "display": "Skyrim Pixel Cursors",
        "pixel": True,
    },
    "realistic": {
        "name": "skyrim-realistic",
        "display": "Skyrim Realistic Cursors",
        "pixel": False,
    },
}


def cur_hotspot(blob: bytes) -> tuple[int, int]:
    reserved, typ, count = struct.unpack_from("<HHH", blob, 0)
    if typ not in (1, 2) or count < 1:
        raise ValueError("not a CUR/ICO container")
    width, height, colors, res, xhot, yhot, size, offset = struct.unpack_from(
        "<BBBBHHII", blob, 6
    )
    return xhot, yhot


def ani_frames(blob: bytes) -> tuple[list[bytes], list[int], int]:
    """Return icon chunks, per-step delays in ms, and the source rate."""
    if blob[:4] != b"RIFF" or blob[8:12] != b"ACON":
        raise ValueError("not an ANI container")
    pos = 12
    frames: list[bytes] = []
    rates: list[int] = []
    jiffies = 8
    while pos + 8 <= len(blob):
        cid = blob[pos:pos + 4]
        length = struct.unpack_from("<I", blob, pos + 4)[0]
        body = blob[pos + 8:pos + 8 + length]
        if cid == b"anih" and len(body) >= 36:
            vals = struct.unpack_from("<9I", body, 0)
            jiffies = vals[8] or 8
        elif cid == b"rate":
            rates = list(struct.unpack_from("<" + "I" * (len(body) // 4), body, 0))
        elif cid == b"LIST" and body[:4] == b"fram":
            p = 4
            while p + 8 <= len(body):
                sid = body[p:p + 4]
                sn = struct.unpack_from("<I", body, p + 4)[0]
                if sid == b"icon":
                    frames.append(body[p + 8:p + 8 + sn])
                p += 8 + sn + (sn & 1)
        pos += 8 + length + (length & 1)
    if not frames:
        raise ValueError("ANI has no icon frames")
    delays = [r or (jiffies * 1000 // 60) for r in rates]
    if len(delays) < len(frames):
        delays += [jiffies * 1000 // 60] * (len(frames) - len(delays))
    return frames, delays[:len(frames)], jiffies


def read_source(name: str) -> tuple[list[bytes], list[int], tuple[int, int]]:
    base = SOURCE / f"Skyrim-{name}"
    if (cur := base.with_suffix(".cur")).exists():
        blob = cur.read_bytes()
        return [blob], [0], cur_hotspot(blob)
    if (ani := base.with_suffix(".ani")).exists():
        frames, delays, _ = ani_frames(ani.read_bytes())
        return frames, delays, cur_hotspot(frames[0])
    raise FileNotFoundError(base)


def open_cur(blob: bytes) -> Image.Image:
    return Image.open(io.BytesIO(blob)).convert("RGBA")


def quantize(image: Image.Image) -> Image.Image:
    source = image.convert("RGBA")
    alpha = source.getchannel("A").point(lambda a: 255 if a >= 128 else 0)
    pixels = source.load()
    out = Image.new("RGBA", source.size, (0, 0, 0, 0))
    dst = out.load()
    for y in range(source.height):
        for x in range(source.width):
            if alpha.getpixel((x, y)) == 0:
                continue
            r, g, b, _ = pixels[x, y]
            best = min(PALETTE, key=lambda p: (r - p[0]) ** 2 + (g - p[1]) ** 2 + (b - p[2]) ** 2)
            dst[x, y] = (*best, 255)
    return out


def frame_at(image: Image.Image, size: int, pixel: bool) -> Image.Image:
    if size == image.width:
        scaled = image.copy()
    elif pixel and size > image.width:
        scaled = image.resize((size, size), Image.NEAREST)
    else:
        scaled = image.resize((size, size), Image.LANCZOS)
    return quantize(scaled) if pixel else scaled


def premultiplied_argb(image: Image.Image) -> bytes:
    out = bytearray()
    pixels = image.get_flattened_data() if hasattr(image, "get_flattened_data") else image.getdata()
    for r, g, b, a in pixels:
        out += struct.pack("<BBBB", b * a // 255, g * a // 255, r * a // 255, a)
    return bytes(out)


def write_xcursor(path: Path, images: list[tuple[int, int, Image.Image, tuple[int, int]]]) -> None:
    ntoc = len(images)
    offset = 16 + 12 * ntoc
    chunks = []
    toc = []
    for nominal, delay, image, (xhot, yhot) in images:
        chunk = struct.pack(
            "<9I", 36, XCURSOR_IMAGE, nominal, 1,
            image.width, image.height, xhot, yhot, delay,
        ) + premultiplied_argb(image)
        toc.append((XCURSOR_IMAGE, nominal, offset))
        chunks.append(chunk)
        offset += len(chunk)
    header = b"Xcur" + struct.pack("<III", 16, 0x00010000, ntoc)
    body = b"".join(struct.pack("<III", *entry) for entry in toc) + b"".join(chunks)
    path.write_bytes(header + body)


def index_theme(display: str) -> str:
    return (
        "[Icon Theme]\n"
        f"Name={display}\n"
        "Comment=Skyrim cursor art by Sirea, CC BY; converted for Wayland\n"
        "Comment=Source: https://www.rw-designer.com/cursor-set/skyrim\n"
        "Inherits=Adwaita\n"
    )


def generate(theme_name: str) -> Path:
    theme = THEMES[theme_name]
    root = ROOT / "themes" / theme_name / "assets" / "cursors" / theme["name"]
    cursors = root / "cursors"
    shutil.rmtree(cursors, ignore_errors=True)
    cursors.mkdir(parents=True, exist_ok=True)

    for source, names in SOURCES.items():
        blobs, delays, (xhot, yhot) = read_source(source)
        images = []
        for blob, delay in zip(blobs, delays):
            frame = open_cur(blob)
            for size in SIZES:
                scaled = frame_at(frame, size, theme["pixel"])
                sx = round(xhot * size / frame.width)
                sy = round(yhot * size / frame.height)
                sx = min(max(sx, 0), size - 1)
                sy = min(max(sy, 0), size - 1)
                images.append((size, delay, scaled, (sx, sy)))
        first = cursors / names[0]
        write_xcursor(first, images)
        for alias in names[1:]:
            target = cursors / alias
            if target.exists():
                target.unlink()
            try:
                os.link(first, target)
            except OSError:
                target.write_bytes(first.read_bytes())

    (root / "index.theme").write_text(index_theme(theme["display"]), encoding="utf-8")
    (root / "cursor.theme").write_text(index_theme(theme["display"]), encoding="utf-8")
    license_file = ROOT / "assets" / "cursors" / "LICENSE"
    if license_file.exists():
        shutil.copy2(license_file, root / "LICENSE")
    return root


def check_xcursor(path: Path) -> tuple[int, int]:
    data = path.read_bytes()
    if data[:4] != b"Xcur":
        raise ValueError(f"{path}: bad magic")
    header, version, ntoc = struct.unpack_from("<III", data, 4)
    if header != 16 or version != 0x00010000:
        raise ValueError(f"{path}: bad header/version")
    for i in range(ntoc):
        typ, subtype, pos = struct.unpack_from("<III", data, header + i * 12)
        if typ != XCURSOR_IMAGE:
            raise ValueError(f"{path}: bad chunk type")
        chunk_header, ctype, nominal, cver, w, h, xhot, yhot, delay = struct.unpack_from(
            "<9I", data, pos
        )
        if chunk_header != 36 or ctype != XCURSOR_IMAGE or cver != 1:
            raise ValueError(f"{path}: bad image header")
        if not (0 <= xhot < w and 0 <= yhot < h):
            raise ValueError(f"{path}: hotspot out of bounds")
        if len(data) < pos + chunk_header + w * h * 4:
            raise ValueError(f"{path}: truncated pixels")
        if nominal not in SIZES:
            raise ValueError(f"{path}: bad nominal size")
    return ntoc, len(data)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--theme", choices=sorted(THEMES), action="append")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()

    themes = args.theme or sorted(THEMES)
    for name in themes:
        root = generate(name)
        if args.check:
            for path in sorted((root / "cursors").iterdir()):
                check_xcursor(path)
        count = len(list((root / "cursors").iterdir()))
        print(f"generated {root.relative_to(ROOT)} ({count} names)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
