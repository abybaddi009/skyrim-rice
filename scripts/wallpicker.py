#!/usr/bin/env python3
"""THE ATLAS OF HOLDS - a floating wallpaper picker for the Skyrim rice.
The compositor's imgborders grand frame is the window edge; the app paints
only the interior.

The holds from assets/holds.json are laid out as a codex: a carved stone
frame, a blurred scene behind it, and the eight hold scenes on the left.
Choosing a scene applies it through hyprpaper and assigns that hold to the
active workspace; a later workspace change re-applies it. BROWSE (or B) opens
a file chooser and records a per-workspace custom wallpaper in the store;
hold.py applies that override on workspace changes. The eight holds stay the
rail; selecting one clears the override. Escape closes without assigning.

Scenes are cached as small JPEGs under $XDG_CACHE_HOME/skyrim-rice/wallpicker
so the atlas opens instantly after the first run. ffmpeg does the scaling;
if it is missing the picker falls back to GdkPixbuf.
"""
from __future__ import annotations

import json
import math
import os
import random
import shutil
import subprocess
import sys
import time
import threading
from dataclasses import dataclass
from pathlib import Path

import gi
import cairo

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import Gdk, GdkPixbuf, Gio, GLib, Gtk

CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config"))
CACHE_HOME = Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache"))
STORE = CONFIG_HOME / "skyrim-rice"
OVERRIDES = STORE / "wallpaper-overrides.json"
CUSTOM_WALLPAPERS = STORE / "wallpapers" / "custom"
IMAGE_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp"}
ROOT = Path(__file__).resolve().parent.parent

BG = "#070b0f"
SURFACE = "#101c23"
BORDER = "#7f989c"
BORDER_DIM = "#2f3f4a"
FG = "#e6dccb"
MUTED = "#8b99a5"
ACCENT = "#c9a86a"
EMBER = "#d98e5c"
TEAL = "#6fd0b8"

FIT_MODES = ("cover", "contain", "tile", "fill")
COMPASS = ("N", "NE", "E", "SE", "S", "SW", "W", "NW")
COMPASS_WORDS = {
    "N": "NORTH", "NE": "NORTH-EAST", "E": "EAST", "SE": "SOUTH-EAST",
    "S": "SOUTH", "SW": "SOUTH-WEST", "W": "WEST", "NW": "NORTH-WEST",
}
ROMAN = ("", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X")
# The compositor's imgborders plugin draws the grand frame outside the
# client; the panel runs to the edge so the stone is the only border.
PANEL_MX = 0
PANEL_MY = 0
CONTENT_TOP = 24
CONTENT_BOTTOM = 24
CONTENT_SIDE = 44


def rgb(hex_color: str) -> tuple[float, float, float]:
    value = hex_color.lstrip("#")
    return tuple(int(value[i:i + 2], 16) / 255 for i in (0, 2, 4))


def installed_theme() -> str:
    try:
        name = (STORE / "theme").read_text().strip()
    except OSError:
        return "realistic"
    return name if name in ("realistic", "pixel") else "realistic"


def read_holds() -> list[dict]:
    for path in (CONFIG_HOME / "hypr" / "holds.json", STORE / "holds.json",
                 ROOT / "assets" / "holds.json"):
        try:
            data = json.loads(path.read_text())
        except (OSError, ValueError):
            continue
        if isinstance(data, list):
            return [item for item in data if isinstance(item, dict)]
    return []


@dataclass(frozen=True)
class Scene:
    index: int
    scene: str
    hold: str
    compass: str
    motto: str
    workspace: int | None
    path: Path
    width: int
    height: int

    @property
    def direction(self) -> str:
        return COMPASS_WORDS.get(self.compass, "")

    @property
    def roman(self) -> str:
        if self.workspace is None:
            return "-"
        return ROMAN[self.workspace] if 0 < self.workspace < len(ROMAN) else str(self.workspace)


def wallpaper_dirs(theme: str) -> list[Path]:
    current = installed_theme()
    store_walls = STORE / "themes" / theme / "assets" / "wallpapers"
    dirs: list[Path] = []
    if theme == current:
        dirs.append(CONFIG_HOME / "hypr" / "wallpapers")
    dirs.append(store_walls)
    if theme == current:
        dirs.append(ROOT / "themes" / theme / "assets" / "wallpapers")
    return [path for path in dirs if path.is_dir()]


def load_scenes(theme: str) -> tuple[list[Scene], Path | None]:
    holds = read_holds()
    wall_dir = next(iter(wallpaper_dirs(theme)), None)
    if wall_dir is None:
        return [], None
    scenes: list[Scene] = []
    seen: set[str] = set()

    for item in holds:
        scene = str(item.get("scene", ""))
        path = wall_dir / f"{scene}.png"
        if not scene or scene in seen or not path.is_file():
            continue
        try:
            _info, width, height = GdkPixbuf.Pixbuf.get_file_info(str(path))
        except Exception:
            width = height = 0
        try:
            workspace = int(item.get("id", 0)) or None
        except (TypeError, ValueError):
            workspace = None
        scenes.append(Scene(
            index=len(scenes), scene=scene, hold=str(item.get("hold", scene.upper())),
            compass=str(item.get("compass", "")), motto=str(item.get("motto", "")),
            workspace=workspace, path=path, width=width, height=height,
        ))
        seen.add(scene)

    for path in sorted(wall_dir.glob("*.png")):
        if path.stem in seen:
            continue
        try:
            _info, width, height = GdkPixbuf.Pixbuf.get_file_info(str(path))
        except Exception:
            width = height = 0
        scenes.append(Scene(
            index=len(scenes), scene=path.stem,
            hold=path.stem.replace("-", " ").replace("_", " ").upper(),
            compass="", motto="", workspace=None, path=path,
            width=width, height=height,
        ))
        seen.add(path.stem)
    return scenes, wall_dir


def active_workspace() -> int | None:
    try:
        out = subprocess.run(["hyprctl", "activeworkspace", "-j"],
                             capture_output=True, text=True, timeout=2, check=True).stdout
        return int(json.loads(out).get("id"))
    except (OSError, subprocess.SubprocessError, ValueError, KeyError):
        return None


def read_overrides() -> dict[int, Path]:
    try:
        data = json.loads(OVERRIDES.read_text())
    except (OSError, ValueError):
        return {}
    if not isinstance(data, dict):
        return {}
    overrides: dict[int, Path] = {}
    for key, value in data.items():
        if not isinstance(value, str):
            continue
        try:
            workspace = int(key)
        except (TypeError, ValueError):
            continue
        path = Path(value).expanduser()
        if path.is_file():
            overrides[workspace] = path
    return overrides


def write_overrides(overrides: dict[int, Path]) -> bool:
    if not overrides:
        try:
            OVERRIDES.unlink()
        except FileNotFoundError:
            pass
        except OSError:
            return False
        return True
    payload = {str(workspace): str(path) for workspace, path in sorted(overrides.items())}
    temp = OVERRIDES.with_name(OVERRIDES.name + ".tmp")
    try:
        STORE.mkdir(parents=True, exist_ok=True)
        temp.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
        os.replace(temp, OVERRIDES)
        return True
    except OSError:
        return False


def set_override(workspace: int, path: Path) -> bool:
    overrides = read_overrides()
    overrides[workspace] = path
    return write_overrides(overrides)


def clear_override(workspace: int) -> None:
    overrides = read_overrides()
    if workspace not in overrides:
        return
    overrides.pop(workspace, None)
    write_overrides(overrides)


def store_custom_wallpaper(source: Path, workspace: int) -> Path:
    """Copy a chosen wallpaper into the persistent store for one workspace."""
    suffix = source.suffix.lower()
    if suffix not in IMAGE_SUFFIXES:
        raise ValueError("use a PNG, JPEG or WebP image")
    if not source.is_file():
        raise FileNotFoundError(str(source))
    stem = "".join(ch if ch.isalnum() or ch in "-_" else "-"
                   for ch in source.stem)[:48].strip("-") or "wallpaper"
    CUSTOM_WALLPAPERS.mkdir(parents=True, exist_ok=True)
    destination = CUSTOM_WALLPAPERS / f"workspace-{workspace}-{stem}{suffix}"
    if source.resolve() != destination.resolve():
        shutil.copy2(source, destination)
    for old in CUSTOM_WALLPAPERS.glob(f"workspace-{workspace}-*"):
        if old != destination and old.is_file():
            try:
                old.unlink()
            except OSError:
                pass
    return destination


def up_to_date(source: Path, cache: Path) -> bool:
    try:
        return cache.is_file() and cache.stat().st_mtime >= source.stat().st_mtime
    except OSError:
        return False


def ffmpeg_scale(source: Path, target: Path, width: int, height: int,
                 blur: bool = False, nearest: bool = False) -> bool:
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        return False
    flags = ":flags=neighbor" if nearest else ""
    filters = (f"scale={width}:{height}:force_original_aspect_ratio=increase"
               f"{flags},crop={width}:{height}")
    if blur:
        filters += ",gblur=sigma=22"
    cmd = [ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-i", str(source),
           "-vf", filters, "-frames:v", "1", "-q:v", "2", str(target)]
    try:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                       timeout=30, check=True)
        return target.is_file()
    except (OSError, subprocess.SubprocessError):
        return False


def pixbuf_scale(source: Path, target: Path, width: int) -> bool:
    try:
        pix = GdkPixbuf.Pixbuf.new_from_file_at_scale(str(source), width, -1, True)
        if target.suffix.lower() == ".png":
            pix.savev(str(target), "png", [], [])
        else:
            pix.savev(str(target), "jpeg", ["quality"], ["86"])
        return target.is_file()
    except Exception:
        return False


class ArtCache:
    """Background generator for the hero, backdrop and row thumbnails."""

    def __init__(self, scenes: list[Scene], theme: str, on_ready) -> None:
        self.scenes = scenes
        self.theme = theme
        self.dir = CACHE_HOME / "skyrim-rice" / "wallpicker" / theme
        self.on_ready = on_ready
        self.lock = threading.Lock()
        self.cv = threading.Condition(self.lock)
        self.queue: list[str] = []
        self.pending: set[str] = set()
        self.ready: set[str] = set()
        self.stopping = False
        try:
            self.dir.mkdir(parents=True, exist_ok=True)
        except OSError:
            pass
        threading.Thread(target=self._worker, name="atlas-art", daemon=True).start()

    def paths(self, scene: str) -> tuple[Path, Path, Path]:
        ext = "png" if self.theme == "pixel" else "jpg"
        return (self.dir / f"{scene}.hero.{ext}", self.dir / f"{scene}.bg.jpg",
                self.dir / f"{scene}.thumb.{ext}")

    def is_ready(self, scene: str) -> bool:
        with self.lock:
            return scene in self.ready

    def request(self, scene: str, front: bool = False) -> None:
        with self.cv:
            if scene in self.ready:
                return
            if scene in self.pending:
                if front and scene in self.queue:
                    self.queue.remove(scene)
                    self.queue.insert(0, scene)
                return
            self.pending.add(scene)
            if front:
                self.queue.insert(0, scene)
            else:
                self.queue.append(scene)
            self.cv.notify()

    def stop(self) -> None:
        with self.cv:
            self.stopping = True
            self.cv.notify_all()

    def _worker(self) -> None:
        by_name = {scene.scene: scene for scene in self.scenes}
        while True:
            with self.cv:
                while not self.queue and not self.stopping:
                    self.cv.wait()
                if self.stopping:
                    return
                name = self.queue.pop(0)
            scene = by_name.get(name)
            try:
                if scene is not None:
                    self._make(scene)
            finally:
                with self.cv:
                    self.pending.discard(name)
                    self.ready.add(name)
            GLib.idle_add(self.on_ready, name)

    def _make(self, scene: Scene) -> None:
        hero, bg, thumb = self.paths(scene.scene)
        if self.theme == "pixel":
            hero_size = (1280, 720)
            thumb_size = (320, 180)
            nearest = True
        else:
            hero_size = (1600, 900)
            thumb_size = (320, 180)
            nearest = False
        if not up_to_date(scene.path, hero):
            if not ffmpeg_scale(scene.path, hero, *hero_size, nearest=nearest):
                pixbuf_scale(scene.path, hero, hero_size[0])
        if self.theme == "realistic" and not up_to_date(scene.path, bg):
            if not ffmpeg_scale(scene.path, bg, 960, 540, blur=True):
                shutil.copyfile(hero, bg) if hero.is_file() else None
        if not up_to_date(scene.path, thumb):
            if not ffmpeg_scale(scene.path, thumb, *thumb_size, nearest=nearest):
                pixbuf_scale(scene.path, thumb, thumb_size[0])


def draw_pixbuf(cr, pix: GdkPixbuf.Pixbuf, x: float, y: float, width: float,
                height: float, mode: str, filt: int) -> None:
    pw, ph = pix.get_width(), pix.get_height()
    if pw <= 0 or ph <= 0 or width <= 0 or height <= 0:
        return
    scale = max(width / pw, height / ph) if mode == "cover" else min(width / pw, height / ph)
    dw, dh = pw * scale, ph * scale
    dx = x + (width - dw) / 2
    dy = y + (height - dh) / 2
    cr.save()
    cr.rectangle(x, y, width, height)
    cr.clip()
    cr.translate(dx, dy)
    cr.scale(scale, scale)
    Gdk.cairo_set_source_pixbuf(cr, pix, 0, 0)
    source = cr.get_source()
    source.set_filter(filt)
    cr.paint()
    cr.restore()


def load_css(theme: str) -> None:
    """Load the atlas CSS above the user's GTK theme.

    The rice's gtk-4.0/gtk.css is a USER-provider stylesheet, so the app needs
    a slightly higher priority to make its own widgets (especially the gold
    action and the silent rail buttons) win over the theme's button rules.
    """
    css = BASE_CSS + (PIXEL_CSS if theme == "pixel" else REALISTIC_CSS)
    provider = Gtk.CssProvider()
    try:
        provider.load_from_data(css.encode("utf-8"))
    except GLib.Error as error:
        print(f"atlas: css: {error.message}", file=sys.stderr)
        return
    display = Gdk.Display.get_default()
    if display is not None:
        Gtk.StyleContext.add_provider_for_display(
            display, provider, 1000)


class Backdrop(Gtk.DrawingArea):
    def __init__(self, theme: str) -> None:
        super().__init__()
        self.theme = theme
        self.pixbuf: GdkPixbuf.Pixbuf | None = None
        self.panel: Gtk.Widget | None = None
        self.stars = self._starfield()
        self.set_draw_func(self._draw)
        self.set_can_target(False)
        self.set_hexpand(True)
        self.set_vexpand(True)

    @staticmethod
    def _starfield() -> list[tuple[float, float, int, tuple[float, float, float]]]:
        rng = random.Random(2011)
        palette = [rgb(MUTED), rgb(BORDER_DIM), rgb(ACCENT), rgb(TEAL)]
        stars = []
        for _ in range(260):
            color = rng.choices(palette, weights=(5, 6, 1, 1))[0]
            stars.append((rng.random(), rng.random(), rng.choice((1, 1, 2)), color))
        return stars

    def set_scene(self, pix: GdkPixbuf.Pixbuf | None) -> None:
        self.pixbuf = pix
        self.queue_draw()

    def _draw(self, _area, cr, width: int, height: int) -> None:
        cr.set_source_rgb(*rgb(BG))
        cr.rectangle(0, 0, width, height)
        cr.fill()
        if self.theme == "realistic" and self.pixbuf is not None:
            draw_pixbuf(cr, self.pixbuf, 0, 0, width, height, "cover",
                        GdkPixbuf.InterpType.BILINEAR)
            cr.set_source_rgba(0.027, 0.043, 0.059, 0.62)
            cr.rectangle(0, 0, width, height)
            cr.fill()
            glow = cairo.RadialGradient(width / 2, height / 2, 0,
                                        width / 2, height / 2, max(width, height) * 0.72)
            glow.add_color_stop_rgba(0.0, 0, 0, 0, 0)
            glow.add_color_stop_rgba(1.0, 0.011, 0.024, 0.035, 0.92)
            cr.set_source(glow)
            cr.rectangle(0, 0, width, height)
            cr.fill()
        elif self.theme == "pixel":
            cr.set_antialias(cairo.ANTIALIAS_NONE)
            for x, y, size, color in self.stars:
                cr.set_source_rgb(*color)
                cr.rectangle(int(x * width), int(y * height), size, size)
                cr.fill()

        self._draw_panel(cr, width, height)

    def _panel_rect(self) -> tuple[float, float, float, float] | None:
        if self.panel is None:
            return None
        alloc = self.panel.get_allocation()
        if alloc.width <= 0 or alloc.height <= 0:
            return None
        return float(alloc.x), float(alloc.y), float(alloc.width), float(alloc.height)

    def _draw_panel(self, cr, width: int, height: int) -> None:
        rect = self._panel_rect()
        if rect is None:
            return
        x, y, w, h = rect
        cr.set_antialias(cairo.ANTIALIAS_DEFAULT)
        if self.theme == "pixel":
            cr.set_source_rgba(0.027, 0.043, 0.059, 0.94)
        else:
            grad = cairo.LinearGradient(0, y, 0, y + h)
            grad.add_color_stop_rgba(0.0, 0.063, 0.110, 0.137, 0.86)
            grad.add_color_stop_rgba(1.0, 0.027, 0.043, 0.059, 0.92)
            cr.set_source(grad)
        cr.rectangle(x, y, w, h)
        cr.fill()
        if self.theme == "pixel":
            cr.set_antialias(cairo.ANTIALIAS_NONE)
            for sx, sy, size, color in self.stars[40:110]:
                cr.set_source_rgba(*color, 0.18)
                cr.rectangle(int(x + sx * w), int(y + sy * h), size, size)
                cr.fill()
            cr.set_antialias(cairo.ANTIALIAS_DEFAULT)

class Thumb(Gtk.DrawingArea):
    def __init__(self, theme: str) -> None:
        super().__init__()
        self.theme = theme
        self.pixbuf: GdkPixbuf.Pixbuf | None = None
        self.set_size_request(88, 46)
        self.set_draw_func(self._draw)

    def set_pixbuf(self, pix: GdkPixbuf.Pixbuf | None) -> None:
        self.pixbuf = pix
        self.queue_draw()

    def _draw(self, _area, cr, width: int, height: int) -> None:
        cr.set_source_rgb(*rgb(BG))
        cr.rectangle(0, 0, width, height)
        cr.fill()
        if self.pixbuf is not None:
            filt = (GdkPixbuf.InterpType.NEAREST if self.theme == "pixel"
                    else GdkPixbuf.InterpType.BILINEAR)
            draw_pixbuf(cr, self.pixbuf, 1, 1, width - 2, height - 2, "cover", filt)
        cr.set_source_rgb(*rgb(BORDER_DIM))
        cr.set_line_width(1)
        cr.rectangle(0.5, 0.5, width - 1, height - 1)
        cr.stroke()


class SceneView(Gtk.DrawingArea):
    def __init__(self, theme: str) -> None:
        super().__init__()
        self.theme = theme
        self.pixbuf: GdkPixbuf.Pixbuf | None = None
        self.set_hexpand(True)
        self.set_vexpand(True)
        self.set_draw_func(self._draw)

    def set_pixbuf(self, pix: GdkPixbuf.Pixbuf | None) -> None:
        self.pixbuf = pix
        self.queue_draw()

    def _draw(self, _area, cr, width: int, height: int) -> None:
        pixel = self.theme == "pixel"
        cr.set_source_rgb(*rgb(BG))
        cr.rectangle(0, 0, width, height)
        cr.fill()
        if self.pixbuf is not None:
            cr.save()
            draw_pixbuf(cr, self.pixbuf, 0, 0, width, height, "cover",
                        GdkPixbuf.InterpType.NEAREST if pixel else GdkPixbuf.InterpType.BILINEAR)
            shade = cairo.LinearGradient(0, height - 90, 0, height)
            shade.add_color_stop_rgba(0, 0, 0, 0, 0)
            shade.add_color_stop_rgba(1, 0.027, 0.043, 0.059, 0.72)
            cr.set_source(shade)
            cr.rectangle(0, 0, width, height)
            cr.fill()
            cr.restore()
        cr.set_source_rgb(*rgb(BORDER if pixel else BORDER_DIM))
        cr.set_line_width(2 if pixel else 1)
        cr.rectangle(1, 1, width - 2, height - 2)
        cr.stroke()
        if pixel:
            cr.set_source_rgb(*rgb(ACCENT))
            cr.set_line_width(2)
            for cx, cy, sx, sy in ((2, 2, 1, 1), (width - 2, 2, -1, 1),
                                   (2, height - 2, 1, -1),
                                   (width - 2, height - 2, -1, -1)):
                cr.move_to(cx, cy + sy * 12)
                cr.line_to(cx, cy)
                cr.line_to(cx + sx * 12, cy)
                cr.stroke()


class Compass(Gtk.DrawingArea):
    def __init__(self, theme: str) -> None:
        super().__init__()
        self.theme = theme
        self.direction = 0
        self.set_size_request(84, 84)
        self.set_draw_func(self._draw)

    def set_direction(self, compass: str) -> None:
        self.direction = COMPASS.index(compass) if compass in COMPASS else 0
        self.queue_draw()

    def _draw(self, _area, cr, width: int, height: int) -> None:
        pixel = self.theme == "pixel"
        cr.set_antialias(cairo.ANTIALIAS_NONE if pixel else cairo.ANTIALIAS_DEFAULT)
        cx, cy = width / 2, height / 2
        radius = min(width, height) / 2 - 8
        line = 2 if pixel else 1
        cr.set_source_rgb(*rgb(BORDER_DIM))
        cr.set_line_width(line)
        cr.arc(cx, cy, radius, 0, math.tau)
        cr.stroke()
        cr.arc(cx, cy, radius * 0.62, 0, math.tau)
        cr.stroke()
        for i in range(8):
            angle = -math.pi / 2 + i * math.pi / 4
            active = i == self.direction
            inner = radius * (0.72 if active else 0.82)
            cr.set_source_rgb(*rgb(ACCENT if active else MUTED))
            cr.set_line_width(3 if pixel else (2 if active else 1))
            cr.move_to(cx + math.cos(angle) * inner, cy + math.sin(angle) * inner)
            cr.line_to(cx + math.cos(angle) * radius, cy + math.sin(angle) * radius)
            cr.stroke()
        cr.select_font_face("Silkscreen" if pixel else "Cinzel",
                            cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL)
        cr.set_font_size(9 if pixel else 10)
        cr.set_source_rgb(*rgb(MUTED))
        for i, letter in ((0, "N"), (2, "E"), (4, "S"), (6, "W")):
            angle = -math.pi / 2 + i * math.pi / 4
            tx = cx + math.cos(angle) * (radius - 13)
            ty = cy + math.sin(angle) * (radius - 13)
            ext = cr.text_extents(letter)
            cr.move_to(tx - ext.width / 2 - ext.x_bearing,
                       ty - ext.height / 2 - ext.y_bearing)
            cr.show_text(letter)
        angle = -math.pi / 2 + self.direction * math.pi / 4
        cr.set_source_rgb(*rgb(ACCENT))
        cr.set_line_width(3 if pixel else 2)
        cr.move_to(cx - math.cos(angle) * 9, cy - math.sin(angle) * 9)
        cr.line_to(cx + math.cos(angle) * (radius * 0.55),
                   cy + math.sin(angle) * (radius * 0.55))
        cr.stroke()
        cr.set_source_rgb(*rgb(ACCENT))
        cr.arc(cx, cy, 3.5 if pixel else 2.5, 0, math.tau)
        cr.fill()


BASE_CSS = f"""
window, .atlas-root {{
    background-color: {BG};
    color: {FG};
    border-radius: 0;
    box-shadow: none;
}}
window.csd {{ border: none; border-radius: 0; }}
.atlas-panel {{ background: transparent; }}
.atlas-title {{ color: {FG}; }}
.atlas-subtitle {{ color: {MUTED}; }}
.atlas-rail-head {{ color: {ACCENT}; }}
.atlas-rule {{ background-color: {BORDER_DIM}; min-height: 1px; }}
.atlas-row {{
    background-color: transparent;
    background-image: none;
    border: none;
    border-left: 3px solid transparent;
    border-radius: 0;
    box-shadow: none;
    padding: 0;
    margin: 0;
    min-height: 0;
}}
button.atlas-row:hover {{
    background-color: rgba(139, 153, 165, 0.08);
    background-image: none;
    color: {FG};
}}
button.atlas-row.selected {{
    background-color: rgba(201, 168, 106, 0.14);
    background-image: none;
    border-left: 3px solid {ACCENT};
}}
button.atlas-row.selected:hover {{
    background-color: rgba(201, 168, 106, 0.18);
    background-image: none;
}}
button.atlas-row.selected:hover .atlas-hold {{ color: {FG}; }}
button.atlas-row.selected:hover .atlas-scene,
button.atlas-row.selected:hover .atlas-numeral {{ color: {ACCENT}; }}
.atlas-hold {{ color: #c9d3d6; }}
.atlas-scene {{ color: {MUTED}; }}
.atlas-row.selected .atlas-hold {{ color: {FG}; }}
.atlas-row.selected .atlas-scene {{ color: {ACCENT}; }}
.atlas-numeral {{ color: {MUTED}; }}
.atlas-row.selected .atlas-numeral {{ color: {ACCENT}; }}
.atlas-name {{ color: {FG}; }}
.atlas-motto {{ color: #b8c3c4; }}
.atlas-meta, .atlas-hint, .atlas-assign {{ color: {MUTED}; }}
.atlas-custom {{ color: {ACCENT}; }}
.atlas-status {{ color: {MUTED}; }}
.atlas-status.error {{ color: {EMBER}; }}
.atlas-loading {{ color: {MUTED}; }}
button.atlas-fit {{
    background-color: transparent;
    background-image: none;
    border: 1px solid {BORDER_DIM};
    border-radius: 0;
    box-shadow: none;
    color: {MUTED};
    padding: 4px 10px;
    min-height: 0;
}}
button.atlas-fit:hover {{ color: {FG}; border-color: {BORDER}; }}
button.atlas-apply {{
    background-color: {ACCENT};
    background-image: none;
    border: 1px solid {FG};
    border-radius: 0;
    box-shadow: none;
    color: {BG};
    padding: 6px 16px;
    min-height: 0;
}}
button.atlas-apply:hover {{ background-color: {FG}; background-image: none; }}
button.atlas-apply label {{ color: {BG}; }}
.atlas-row:hover .atlas-hold {{ color: {FG}; }}
.atlas-row:hover .atlas-scene, .atlas-row:hover .atlas-numeral {{ color: {ACCENT}; }}
scrolledwindow, viewport {{ background: transparent; }}
"""

REALISTIC_CSS = f"""
.atlas-realistic .atlas-title {{ font-family: "Cinzel"; font-size: 28px; letter-spacing: 8px; }}
.atlas-realistic .atlas-subtitle {{ font-family: "Oswald"; font-size: 10px; letter-spacing: 3px; }}
.atlas-realistic .atlas-rail-head {{ font-family: "Cinzel"; font-size: 11px; letter-spacing: 4px; }}
.atlas-realistic .atlas-hold {{ font-family: "Cinzel"; font-size: 15px; letter-spacing: 2px; }}
.atlas-realistic .atlas-scene {{ font-family: "Oswald"; font-size: 9px; letter-spacing: 2px; }}
.atlas-realistic .atlas-numeral {{ font-family: "Cinzel"; font-size: 13px; }}
.atlas-realistic .atlas-name {{ font-family: "Cinzel"; font-size: 28px; letter-spacing: 3px; }}
.atlas-realistic .atlas-motto {{ font-family: "EB Garamond"; font-style: italic; font-size: 16px; }}
.atlas-realistic .atlas-meta {{ font-family: "Oswald"; font-size: 10px; letter-spacing: 2px; }}
.atlas-realistic .atlas-assign {{ font-family: "Oswald"; font-size: 9px; letter-spacing: 2px; }}
.atlas-realistic .atlas-custom {{ font-family: "Oswald"; font-size: 9px; letter-spacing: 2px; }}
.atlas-realistic .atlas-hint {{ font-family: "Oswald"; font-size: 9px; letter-spacing: 2px; }}
.atlas-realistic .atlas-status {{ font-family: "Oswald"; font-size: 10px; letter-spacing: 1px; }}
.atlas-realistic .atlas-loading {{ font-family: "Cinzel"; font-size: 12px; letter-spacing: 5px; }}
.atlas-realistic .atlas-direction {{ font-family: "Oswald"; font-size: 9px; letter-spacing: 3px; }}
.atlas-realistic .atlas-fit, .atlas-realistic button.atlas-apply {{
    font-family: "Oswald"; font-size: 10px; letter-spacing: 2px;
}}
"""

PIXEL_CSS = f"""
.atlas-pixel .atlas-title {{ font-family: "Silkscreen"; font-size: 18px; letter-spacing: 2px; }}
.atlas-pixel .atlas-subtitle {{ font-family: "Silkscreen"; font-size: 9px; letter-spacing: 0; }}
.atlas-pixel .atlas-rail-head {{ font-family: "Silkscreen"; font-size: 9px; letter-spacing: 1px; }}
.atlas-pixel .atlas-hold {{ font-family: "Silkscreen"; font-size: 10px; letter-spacing: 0; }}
.atlas-pixel .atlas-scene {{ font-family: "Silkscreen"; font-size: 8px; letter-spacing: 0; }}
.atlas-pixel .atlas-numeral {{ font-family: "Silkscreen"; font-size: 10px; }}
.atlas-pixel .atlas-name {{ font-family: "Silkscreen"; font-size: 17px; letter-spacing: 1px; }}
.atlas-pixel .atlas-motto {{ font-family: "Silkscreen"; font-size: 9px; letter-spacing: 0; }}
.atlas-pixel .atlas-meta {{ font-family: "Silkscreen"; font-size: 8px; letter-spacing: 0; }}
.atlas-pixel .atlas-assign {{ font-family: "Silkscreen"; font-size: 8px; letter-spacing: 0; }}
.atlas-pixel .atlas-custom {{ font-family: "Silkscreen"; font-size: 8px; letter-spacing: 0; }}
.atlas-pixel .atlas-hint {{ font-family: "Silkscreen"; font-size: 8px; letter-spacing: 0; }}
.atlas-pixel .atlas-status {{ font-family: "Silkscreen"; font-size: 8px; letter-spacing: 0; }}
.atlas-pixel .atlas-loading {{ font-family: "Silkscreen"; font-size: 9px; letter-spacing: 1px; }}
.atlas-pixel .atlas-direction {{ font-family: "Silkscreen"; font-size: 8px; letter-spacing: 1px; }}
.atlas-pixel .atlas-rule {{ min-height: 2px; background-color: {BORDER}; }}
.atlas-pixel .atlas-row {{ border-left-width: 2px; }}
.atlas-pixel button.atlas-fit {{ border-width: 2px; padding: 3px 8px; }}
.atlas-pixel button.atlas-apply {{ border-width: 2px; padding: 5px 12px; }}
.atlas-pixel .atlas-fit, .atlas-pixel button.atlas-apply {{
    font-family: "Silkscreen"; font-size: 9px; letter-spacing: 0;
}}
.atlas-pixel .atlas-thumb-frame {{ border: 2px solid {BORDER_DIM}; }}
"""


class PickerUI:
    def __init__(self, app: Gtk.Application, theme: str, scenes: list[Scene],
                 initial: int) -> None:
        self.app = app
        self.theme = theme
        self.scenes = scenes
        self.initial = initial
        self.selected = initial
        self.fit = 0
        self.workspace = active_workspace()
        self.custom_path = (read_overrides().get(self.workspace)
                            if self.workspace is not None else None)
        self._browse_dialog: Gtk.FileChooserNative | None = None
        self.pixbufs: dict[str, tuple[GdkPixbuf.Pixbuf | None,
                                      GdkPixbuf.Pixbuf | None]] = {}
        self.rows: list[tuple[Gtk.Button, Thumb]] = []
        load_css(theme)
        self.art = ArtCache(scenes, theme, self._art_ready)
        self.window = self._build()
        self.art.request(self.scenes[self.selected].scene, front=True)
        for scene in self.scenes:
            self.art.request(scene.scene)
        self.select(self.selected, first=True)
        self._install_actions()
        self.window.present()

    def _install_actions(self) -> None:
        action = Gio.SimpleAction.new("apply", GLib.VariantType.new("i"))
        action.connect("activate", self._action_apply)
        self.app.add_action(action)
        browse = Gio.SimpleAction.new("browse", None)
        browse.connect("activate", self._action_browse)
        self.app.add_action(browse)

    def _action_apply(self, _action, parameter) -> None:
        self.select(parameter.get_int32())
        self.apply()

    def _action_browse(self, _action, _parameter) -> None:
        self.browse()

    # ---- construction -------------------------------------------------
    def _build(self) -> Gtk.ApplicationWindow:
        window = Gtk.ApplicationWindow(application=self.app)
        window.set_title("The Atlas of Holds")
        window.set_decorated(False)
        window.set_default_size(1600, 900)
        window.add_css_class("atlas-root")
        window.add_css_class("atlas-pixel" if self.theme == "pixel" else "atlas-realistic")
        window.connect("close-request", self._on_close)

        self.backdrop = Backdrop(self.theme)
        self.panel = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        self.panel.add_css_class("atlas-panel")
        self.panel.set_margin_top(PANEL_MY)
        self.panel.set_margin_bottom(PANEL_MY)
        self.panel.set_margin_start(PANEL_MX)
        self.panel.set_margin_end(PANEL_MX)
        self.panel.set_hexpand(True)
        self.panel.set_vexpand(True)
        self.panel.set_halign(Gtk.Align.FILL)
        self.panel.set_valign(Gtk.Align.FILL)
        self.backdrop.panel = self.panel

        content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        content.set_margin_top(CONTENT_TOP)
        content.set_margin_bottom(CONTENT_BOTTOM)
        content.set_margin_start(CONTENT_SIDE)
        content.set_margin_end(CONTENT_SIDE)
        content.set_hexpand(True)
        content.set_vexpand(True)
        self.panel.append(content)

        content.append(self._build_header())
        rule = Gtk.Box()
        rule.add_css_class("atlas-rule")
        rule.set_size_request(-1, 2 if self.theme == "pixel" else 1)
        content.append(rule)
        body_widget = self._build_body()
        content.append(body_widget)
        footer_widget = self._build_footer()
        content.append(footer_widget)
        self._dbg_content = content
        self._dbg_body = body_widget
        self._dbg_footer = footer_widget
        self._dbg_rail = body_widget.get_first_child()


        overlay = Gtk.Overlay()
        overlay.set_child(self.backdrop)
        overlay.add_overlay(self.panel)
        overlay.set_measure_overlay(self.panel, False)
        window.set_child(overlay)

        key = Gtk.EventControllerKey()
        key.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
        key.connect("key-pressed", self._on_key)
        window.add_controller(key)
        return window

    def _build_header(self) -> Gtk.Widget:
        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=24)
        header.set_valign(Gtk.Align.CENTER)

        titles = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        titles.set_hexpand(True)
        title = Gtk.Label(label="THE ATLAS OF HOLDS")
        title.add_css_class("atlas-title")
        title.set_xalign(0.0)
        titles.append(title)
        subtitle = Gtk.Label(
            label="EIGHT HOLDINGS · SET THE HOLD" if self.theme == "realistic"
            else "EIGHT HOLDINGS - SET THE HOLD")
        subtitle.add_css_class("atlas-subtitle")
        subtitle.set_xalign(0.0)
        titles.append(subtitle)
        header.append(titles)

        compass_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
        compass_box.set_valign(Gtk.Align.CENTER)
        self.compass = Compass(self.theme)
        compass_box.append(self.compass)
        self.direction = Gtk.Label(label="")
        self.direction.add_css_class("atlas-direction")
        self.direction.set_xalign(0.5)
        compass_box.append(self.direction)
        header.append(compass_box)
        return header

    def _build_body(self) -> Gtk.Widget:
        body = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=36)
        body.set_hexpand(True)
        body.set_vexpand(True)

        rail = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        rail.set_size_request(390, -1)
        rail_head = Gtk.Label(label="THE EIGHT HOLDS" if self.theme == "realistic"
                              else "EIGHT HOLDS")
        rail_head.add_css_class("atlas-rail-head")
        rail_head.set_xalign(0.0)
        rail.append(rail_head)
        rail_rule = Gtk.Box()
        rail_rule.add_css_class("atlas-rule")
        rail_rule.set_size_request(-1, 2 if self.theme == "pixel" else 1)
        rail.append(rail_rule)

        rows = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        for index, scene in enumerate(self.scenes):
            button = Gtk.Button()
            button.add_css_class("atlas-row")
            button.set_can_focus(False)
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            row.set_margin_start(8)
            row.set_margin_end(8)
            row.set_margin_top(2)
            row.set_margin_bottom(2)

            numeral = Gtk.Label(label=scene.roman)
            numeral.add_css_class("atlas-numeral")
            numeral.set_size_request(26, -1)
            numeral.set_xalign(1.0)
            row.append(numeral)

            thumb = Thumb(self.theme)
            row.append(thumb)

            text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
            text.set_valign(Gtk.Align.CENTER)
            name = Gtk.Label(label=scene.hold)
            name.add_css_class("atlas-hold")
            name.set_xalign(0.0)
            text.append(name)
            sub = Gtk.Label(
                label=f"{scene.scene.upper()} · {scene.direction}" if scene.direction
                else scene.scene.upper())
            sub.add_css_class("atlas-scene")
            sub.set_xalign(0.0)
            text.append(sub)
            row.append(text)
            button.set_child(row)
            button.set_size_request(-1, 54)
            button.connect("clicked", lambda _b, i=index: self.select(i))
            rows.append(button)
            self.rows.append((button, thumb))

        scroller = Gtk.ScrolledWindow()
        scroller.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroller.set_child(rows)
        scroller.set_vexpand(True)
        rail.append(scroller)
        body.append(rail)

        hero_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        hero_box.set_hexpand(True)
        hero_box.set_vexpand(True)

        hero_overlay = Gtk.Overlay()
        hero_overlay.set_hexpand(True)
        hero_overlay.set_vexpand(True)
        self.hero = SceneView(self.theme)
        hero_overlay.set_child(self.hero)
        self.loading = Gtk.Label(label="CONSULTING THE SCROLLS" if self.theme == "realistic"
                                 else "LOADING HOLD")
        self.loading.add_css_class("atlas-loading")
        self.loading.set_halign(Gtk.Align.CENTER)
        self.loading.set_valign(Gtk.Align.CENTER)
        hero_overlay.add_overlay(self.loading)
        hero_box.append(hero_overlay)

        meta_rule = Gtk.Box()
        meta_rule.add_css_class("atlas-rule")
        meta_rule.set_size_request(-1, 2 if self.theme == "pixel" else 1)
        hero_box.append(meta_rule)

        self.name_label = Gtk.Label(label="")
        self.name_label.add_css_class("atlas-name")
        self.name_label.set_xalign(0.0)
        hero_box.append(self.name_label)
        self.motto_label = Gtk.Label(label="")
        self.motto_label.add_css_class("atlas-motto")
        self.motto_label.set_xalign(0.0)
        hero_box.append(self.motto_label)
        self.meta_label = Gtk.Label(label="")
        self.meta_label.add_css_class("atlas-meta")
        self.meta_label.set_xalign(0.0)
        hero_box.append(self.meta_label)
        self.assign_label = Gtk.Label(label="ASSIGNS THE HOLD TO THIS WORKSPACE")
        self.assign_label.add_css_class("atlas-assign")
        self.assign_label.set_xalign(0.0)
        hero_box.append(self.assign_label)

        self.custom_label = Gtk.Label(label="")
        self.custom_label.add_css_class("atlas-custom")
        self.custom_label.set_xalign(0.0)
        if self.custom_path is not None:
            self.custom_label.set_text(
                f"CUSTOM WALLPAPER · {self.custom_path.name.upper()} · "
                "SET THE SCENE RESTORES THE HOLD")
        self.custom_label.set_visible(self.custom_path is not None)
        hero_box.append(self.custom_label)
        body.append(hero_box)
        return body

    def _build_footer(self) -> Gtk.Widget:
        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        footer.set_valign(Gtk.Align.CENTER)

        self.fit_button = Gtk.Button()
        self.fit_button.add_css_class("atlas-fit")
        self.fit_button.connect("clicked", lambda _b: self.cycle_fit())
        footer.append(self.fit_button)

        self.status = Gtk.Label(label="")
        self.status.add_css_class("atlas-status")
        self.status.set_xalign(0.0)
        self.status.set_hexpand(True)
        self.status.set_visible(False)
        footer.append(self.status)

        self.browse_button = Gtk.Button(label="BROWSE · YOUR OWN"
                                        if self.theme == "realistic" else "BROWSE")
        self.browse_button.add_css_class("atlas-fit")
        self.browse_button.connect("clicked", lambda _b: self.browse())
        footer.append(self.browse_button)

        hint = Gtk.Label(label="UP/DOWN CHOOSE · ENTER SET · F FIT · B BROWSE · ESC CLOSE"
                         if self.theme == "realistic"
                         else "UP/DOWN - ENTER - F - B - ESC")
        hint.add_css_class("atlas-hint")
        footer.append(hint)

        self.apply_button = Gtk.Button(label="SET THE SCENE" if self.theme == "realistic"
                                       else "SET SCENE")
        self.apply_button.add_css_class("atlas-apply")
        self.apply_button.connect("clicked", lambda _b: self.apply())
        footer.append(self.apply_button)
        return footer

    # ---- state --------------------------------------------------------
    def _on_close(self, _window) -> bool:
        self.art.stop()
        self.app.quit()
        return False

    def _art_ready(self, scene: str) -> bool:
        self._load_thumb(scene)
        if self.scenes[self.selected].scene == scene:
            self._load_preview(scene)
        return False

    def _load_thumb(self, scene: str) -> None:
        for index, entry in enumerate(self.scenes):
            if entry.scene != scene:
                continue
            thumb = self.rows[index][1]
            try:
                pix = GdkPixbuf.Pixbuf.new_from_file(
                    str(self.art.paths(scene)[2]))
            except Exception:
                pix = None
            thumb.set_pixbuf(pix)
            return

    def _load_preview(self, scene: str) -> None:
        if scene not in self.pixbufs:
            hero_path, bg_path, _thumb_path = self.art.paths(scene)
            source = next(item.path for item in self.scenes if item.scene == scene)
            try:
                hero = GdkPixbuf.Pixbuf.new_from_file(
                    str(hero_path if hero_path.is_file() else source))
            except Exception:
                hero = None
            bg = None
            if self.theme == "realistic":
                try:
                    bg = GdkPixbuf.Pixbuf.new_from_file(
                        str(bg_path if bg_path.is_file() else hero_path))
                except Exception:
                    bg = hero
            self.pixbufs[scene] = (hero, bg)
        hero, bg = self.pixbufs[scene]
        self.hero.set_pixbuf(hero)
        self.backdrop.set_scene(bg)
        self.loading.set_visible(hero is None)

    def select(self, index: int, first: bool = False) -> None:
        index = max(0, min(len(self.scenes) - 1, index))
        self.selected = index
        for row_index, (button, _thumb) in enumerate(self.rows):
            if row_index == index:
                button.add_css_class("selected")
            else:
                button.remove_css_class("selected")
        scene = self.scenes[index]
        self.name_label.set_text(scene.hold)
        self.motto_label.set_text(scene.motto)
        meta = f"WORKSPACE {scene.roman}"
        if scene.direction:
            meta += f" · {scene.direction}"
        meta += f" · {scene.scene.upper()}"
        if scene.width and scene.height:
            meta += f" · {scene.width}×{scene.height}"
        meta += f" · {FIT_MODES[self.fit].upper()}"
        self.meta_label.set_text(meta)
        self.direction.set_text(scene.direction or "UNBOUND")
        self.compass.set_direction(scene.compass)
        self._update_fit_label()
        self.status.set_visible(False)
        if self.art.is_ready(scene.scene):
            self._load_preview(scene.scene)
            self._load_thumb(scene.scene)
        else:
            self.hero.set_pixbuf(None)
            self.backdrop.set_scene(None)
            self.loading.set_visible(True)
            self.art.request(scene.scene, front=True)

    def _update_fit_label(self) -> None:
        label = FIT_MODES[self.fit].upper()
        self.fit_button.set_label(f"FIT · {label}" if self.theme == "realistic"
                                  else f"FIT: {label}")

    def cycle_fit(self) -> None:
        self.fit = (self.fit + 1) % len(FIT_MODES)
        scene = self.scenes[self.selected]
        self._update_fit_label()
        meta = self.meta_label.get_text()
        if " · " in meta:
            base = meta.rsplit(" · ", 1)[0]
            self.meta_label.set_text(base + f" · {FIT_MODES[self.fit].upper()}")
        else:
            self.meta_label.set_text(meta + f" · {FIT_MODES[self.fit].upper()}")

    def _on_key(self, _controller, keyval, _keycode, _state) -> bool:
        name = Gdk.keyval_name(keyval) or ""
        if name == "Escape":
            self.window.close()
            return True
        if name in ("Return", "KP_Enter", "space"):
            self.apply()
            return True
        if name in ("Down", "Right", "j", "n"):
            self.select(self.selected + 1)
            return True
        if name in ("Up", "Left", "k", "p"):
            self.select(self.selected - 1)
            return True
        if name in ("Home",):
            self.select(0)
            return True
        if name in ("End",):
            self.select(len(self.scenes) - 1)
            return True
        if name in ("f", "F"):
            self.cycle_fit()
            return True
        if name in ("b", "B"):
            self.browse()
            return True
        if name.isdigit() and name != "0":
            value = int(name) - 1
            if value < len(self.scenes):
                self.select(value)
            return True
        return False

    def _ensure_hyprpaper(self) -> None:
        """Recover a daemon that died after login; hyprpaper 0.8.5 can abort."""
        if shutil.which("hyprpaper") is None:
            return
        probe = subprocess.run(["pgrep", "-x", "hyprpaper"],
                               stdout=subprocess.DEVNULL,
                               stderr=subprocess.DEVNULL)
        if probe.returncode == 0:
            return
        try:
            subprocess.Popen(["hyprpaper"], stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL, start_new_session=True)
        except OSError:
            return
        # The IPC socket can appear before the startup config has been applied;
        # wait for the daemon and for that first wallpaper to settle, otherwise
        # the config's hold scene overwrites the scene just chosen here.
        deadline = time.monotonic() + 2.0
        while time.monotonic() < deadline:
            try:
                probe = subprocess.run(
                    ["hyprctl", "hyprpaper", "listactive"],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                    timeout=1)
            except subprocess.TimeoutExpired:
                probe = None
            if probe is not None and probe.returncode == 0:
                break
            time.sleep(0.08)
        # Let the daemon's startup config (the hold wallpaper) land first.
        time.sleep(0.5)

    def _persist_choice(self, scene: Scene, workspace: int | None) -> None:
        """Make the chosen hold the hold for the active workspace.

        Writes both the live map and the bundled map so a theme switch keeps
        the assignment; the runtime hold state updates the bar and lock at
        once. Previewing with --theme still records the hold's name, which is
        theme-independent.
        """
        if workspace is None:
            return
        clear_override(workspace)
        changed = False
        for path in (CONFIG_HOME / "hypr" / "holds.json", STORE / "holds.json"):
            try:
                entries = json.loads(path.read_text())
            except (OSError, ValueError):
                continue
            if not isinstance(entries, list):
                continue
            found = False
            for entry in entries:
                if not isinstance(entry, dict):
                    continue
                try:
                    entry_id = int(entry.get("id"))
                except (TypeError, ValueError):
                    continue
                if entry_id == workspace:
                    entry.update(hold=scene.hold, scene=scene.scene,
                                 compass=scene.compass, motto=scene.motto)
                    found = True
                    break
            if not found:
                continue
            try:
                path.write_text(json.dumps(entries, indent=2) + "\n")
                changed = True
            except OSError:
                pass
        if not changed:
            return
        runtime = os.environ.get("XDG_RUNTIME_DIR")
        state_dir = Path(runtime) if runtime else (Path.home() / ".cache")
        try:
            state_dir.mkdir(parents=True, exist_ok=True)
            (state_dir / "skyrim-hold").write_text(
                f"{workspace}|{scene.hold}|{scene.scene}", encoding="utf-8")
        except OSError:
            pass

    def _show_error(self, message: str) -> None:
        self.status.set_text(message)
        self.status.add_css_class("error")
        self.status.set_visible(True)

    def _apply_wallpaper(self, path: Path, mode: str) -> tuple[bool, str]:
        self._ensure_hyprpaper()
        message = ""
        for attempt in range(8):
            try:
                result = subprocess.run(
                    ["hyprctl", "hyprpaper", "wallpaper", f",{path},{mode}"],
                    capture_output=True, text=True, timeout=2)
            except subprocess.TimeoutExpired:
                message = "hyprpaper did not answer"
            except (OSError, subprocess.SubprocessError) as exc:
                message = str(exc)
                break
            else:
                if result.returncode == 0:
                    return True, ""
                message = result.stderr.strip()
            if attempt < 7:
                time.sleep(0.2)
        return False, message or f"hyprpaper refused {path}"

    def apply(self) -> None:
        scene = self.scenes[self.selected]
        ok, message = self._apply_wallpaper(scene.path, FIT_MODES[self.fit])
        if ok:
            self._persist_choice(scene, active_workspace())
            self.window.close()
            return
        self._show_error(message)

    def browse(self) -> None:
        dialog = Gtk.FileChooserNative.new(
            "Choose a wallpaper", self.window, Gtk.FileChooserAction.OPEN,
            "USE THIS" if self.theme == "realistic" else "USE", "CANCEL")
        image_filter = Gtk.FileFilter()
        image_filter.set_name("Wallpaper images")
        for mime in ("image/png", "image/jpeg", "image/webp"):
            image_filter.add_mime_type(mime)
        dialog.add_filter(image_filter)
        pictures = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_PICTURES)
        if pictures:
            try:
                dialog.set_current_folder(Gio.File.new_for_path(pictures))
            except Exception:
                pass
        self._browse_dialog = dialog
        dialog.connect("response", self._on_browse_response)
        dialog.show()

    def _on_browse_response(self, dialog, response) -> None:
        self._browse_dialog = None
        if response == Gtk.ResponseType.ACCEPT:
            chosen = dialog.get_file()
            path = chosen.get_path() if chosen is not None else None
            if path:
                self._apply_custom(Path(path))
        dialog.destroy()

    def _apply_custom(self, source: Path) -> None:
        workspace = active_workspace()
        if workspace is None:
            workspace = self.workspace
        hold_workspaces = {scene.workspace for scene in self.scenes
                           if scene.workspace is not None}
        if workspace is None or workspace not in hold_workspaces:
            self._show_error("CUSTOM WALLPAPERS BIND TO A HOLD WORKSPACE")
            return
        try:
            _image, width, _height = GdkPixbuf.Pixbuf.get_file_info(str(source))
        except Exception:
            self._show_error("could not read that image")
            return
        if not width:
            self._show_error("could not read that image")
            return
        if source.suffix.lower() not in IMAGE_SUFFIXES:
            self._show_error("USE A PNG, JPEG OR WEBP IMAGE")
            return
        try:
            destination = store_custom_wallpaper(source, workspace)
        except (OSError, ValueError) as exc:
            self._show_error(str(exc))
            return
        ok, message = self._apply_wallpaper(destination, FIT_MODES[self.fit])
        if not ok:
            self._show_error(message)
            return
        if not set_override(workspace, destination):
            self._show_error("could not record the custom wallpaper")
            return
        self.window.close()


def main() -> int:
    theme = installed_theme()
    wanted: str | None = None
    args = list(sys.argv[1:])
    while args:
        arg = args.pop(0)
        if arg == "--theme" and args:
            theme = args.pop(0)
        elif arg.startswith("--theme="):
            theme = arg.split("=", 1)[1]
        elif arg == "--scene" and args:
            wanted = args.pop(0).lower()
        elif arg.startswith("--scene="):
            wanted = arg.split("=", 1)[1].lower()
        elif arg in ("-h", "--help"):
            print("usage: wallpicker.py [--theme realistic|pixel] [--scene NAME]")
            return 0
        else:
            print(f"wallpicker: unknown argument {arg}", file=sys.stderr)
            return 2
    if theme not in ("realistic", "pixel"):
        theme = "realistic"

    scenes, _wall_dir = load_scenes(theme)
    app = Gtk.Application(application_id="org.skyrim.rice.Atlas")
    app._ui = None  # type: ignore[attr-defined]

    def activate(application) -> None:
        if getattr(application, "_ui", None) is not None:
            return
        if not scenes:
            window = Gtk.ApplicationWindow(application=application)
            window.set_title("The Atlas of Holds")
            window.set_default_size(640, 260)
            label = Gtk.Label(label="NO WALLPAPERS FOUND")
            label.add_css_class("atlas-title")
            label.add_css_class("atlas-realistic")
            window.set_child(label)
            window.present()
            return
        workspace = active_workspace()
        initial = 0
        for index, scene in enumerate(scenes):
            if workspace is not None and scene.workspace == workspace:
                initial = index
                break
        if wanted is not None:
            for index, scene in enumerate(scenes):
                if wanted in (scene.scene.lower(), scene.hold.lower()):
                    initial = index
                    break
        application._ui = PickerUI(application, theme, scenes, initial)

    app.connect("activate", activate)
    try:
        return app.run([])
    finally:
        ui = getattr(app, "_ui", None)
        if ui is not None:
            ui.art.stop()


if __name__ == "__main__":
    raise SystemExit(main())
