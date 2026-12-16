#!/usr/bin/env python3
"""Skyrim clipboard archive backend.

SQLite-backed clipboard history for the Quickshell clipboard panel. Capture
runs under `wl-paste --watch`, copies back through `wl-copy`, and keeps pinned
entries, image blobs, previews and user settings outside the QML layer.

Commands:
  capture
  list
  show ID
  copy ID
  pin ID 0|1
  delete ID
  clear
  config [set KEY VALUE]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import sqlite3
import struct
import subprocess
import sys
import time
from pathlib import Path

DEFAULTS = {
    "autoPaste": True,
    "maxItems": 100,
    "captureImages": True,
    "clearKeepsPinned": True,
}
BOOL_KEYS = ("autoPaste", "captureImages", "clearKeepsPinned")
MIN_ITEMS = 10
MAX_ITEMS = 1000
MAX_TEXT_BYTES = 5 * 1024 * 1024
MAX_IMAGE_BYTES = 64 * 1024 * 1024
PREVIEW_CHARS = 160
SEARCH_CHARS = 2048
SHOW_CHARS = 8000
IMAGE_MIME = {
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".gif": "image/gif",
    ".webp": "image/webp",
}
IMAGE_EXT = {
    "image/png": ".png",
    "image/jpeg": ".jpg",
    "image/gif": ".gif",
    "image/webp": ".webp",
}
TEXT_TYPES = (
    "text/plain;charset=utf-8",
    "text/plain",
    "UTF8_STRING",
    "STRING",
)


def config_path() -> Path:
    base = Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config"))
    return base / "skyrim-rice" / "clipboard.json"


def data_dir() -> Path:
    base = Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache"))
    return base / "skyrim-rice" / "clipboard"


def db_path() -> Path:
    return data_dir() / "history.db"


def blobs_dir() -> Path:
    return data_dir() / "blobs"


def atomic_write(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    tmp = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    try:
        tmp.write_bytes(data)
        os.chmod(tmp, 0o600)
        os.replace(tmp, path)
    finally:
        try:
            tmp.unlink()
        except FileNotFoundError:
            pass


def load_settings() -> dict:
    cfg = dict(DEFAULTS)
    try:
        raw = json.loads(config_path().read_text(encoding="utf-8"))
    except (FileNotFoundError, OSError, ValueError):
        return cfg
    if not isinstance(raw, dict):
        return cfg
    for key in BOOL_KEYS:
        if isinstance(raw.get(key), bool):
            cfg[key] = raw[key]
    value = raw.get("maxItems")
    if isinstance(value, int) and not isinstance(value, bool):
        cfg["maxItems"] = max(MIN_ITEMS, min(MAX_ITEMS, value))
    return cfg


def save_settings(cfg: dict) -> None:
    payload = {key: cfg[key] for key in DEFAULTS}
    atomic_write(config_path(), (json.dumps(payload, indent=2) + "\n").encode("utf-8"))


def settings_payload(cfg: dict) -> dict:
    out = dict(cfg)
    out["wtypeAvailable"] = shutil.which("wtype") is not None
    out["configPath"] = str(config_path())
    return out


def parse_bool(value: str) -> bool:
    raw = value.strip().lower()
    if raw in ("1", "true", "yes", "on"):
        return True
    if raw in ("0", "false", "no", "off"):
        return False
    raise ValueError(f"expected true/false, got {value!r}")


def connect() -> sqlite3.Connection:
    data_dir().mkdir(parents=True, exist_ok=True, mode=0o700)
    blobs_dir().mkdir(parents=True, exist_ok=True, mode=0o700)
    conn = sqlite3.connect(db_path(), timeout=3.0)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA busy_timeout = 3000")
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            digest TEXT NOT NULL UNIQUE,
            kind TEXT NOT NULL,
            mime TEXT NOT NULL,
            content BLOB,
            blob_file TEXT,
            preview TEXT NOT NULL,
            size INTEGER NOT NULL,
            width INTEGER NOT NULL DEFAULT 0,
            height INTEGER NOT NULL DEFAULT 0,
            pinned INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
        )
        """
    )
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_items_order "
        "ON items(pinned DESC, updated_at DESC, id DESC)"
    )
    conn.commit()
    try:
        os.chmod(db_path(), 0o600)
    except OSError:
        pass
    return conn


def remove_orphan_blobs(conn: sqlite3.Connection) -> None:
    referenced = {
        row[0]
        for row in conn.execute(
            "SELECT blob_file FROM items WHERE blob_file IS NOT NULL"
        )
    }
    root = blobs_dir()
    if not root.exists():
        return
    for path in root.iterdir():
        if path.is_file() and path.name not in referenced:
            try:
                path.unlink()
            except OSError:
                pass


def prune(conn: sqlite3.Connection, max_items: int) -> None:
    rows = conn.execute(
        "SELECT id FROM items WHERE pinned = 0 "
        "ORDER BY updated_at DESC, id DESC"
    ).fetchall()
    doomed = [row["id"] for row in rows[max(0, max_items):]]
    if not doomed:
        return
    conn.executemany("DELETE FROM items WHERE id = ?", [(item_id,) for item_id in doomed])
    conn.commit()
    remove_orphan_blobs(conn)


def format_size(size: int) -> str:
    if size < 1024:
        return f"{size} B"
    if size < 1024 * 1024:
        return f"{size / 1024:.1f} KB"
    return f"{size / (1024 * 1024):.1f} MB"


def summarize_text(text: str) -> str:
    cleaned = re.sub(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]+", " ", text)
    cleaned = re.sub(r"\s+", " ", cleaned).strip()
    if not cleaned:
        return "(empty text)"
    if len(cleaned) > PREVIEW_CHARS:
        return cleaned[:PREVIEW_CHARS].rstrip() + "..."
    return cleaned


def image_preview(mime: str, width: int, height: int, size: int) -> str:
    detail = ""
    if width > 0 and height > 0:
        detail = f"{width}x{height}"
    else:
        detail = mime.split("/", 1)[-1].upper()
    return f"Image - {detail} - {format_size(size)}"


def detect_image_mime(data: bytes) -> str:
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if data[:6] in (b"GIF87a", b"GIF89a"):
        return "image/gif"
    if len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp"
    return ""


def image_dimensions(data: bytes, mime: str) -> tuple[int, int]:
    try:
        if mime == "image/png" and len(data) >= 24 and data[12:16] == b"IHDR":
            width, height = struct.unpack(">II", data[16:24])
            return int(width), int(height)
        if mime == "image/gif" and len(data) >= 10:
            width, height = struct.unpack("<HH", data[6:10])
            return int(width), int(height)
        if mime == "image/jpeg":
            i = 2
            length = len(data)
            while i + 9 < length:
                while i < length and data[i] == 0xFF:
                    i += 1
                if i >= length:
                    break
                marker = data[i]
                i += 1
                if marker in (0xD8, 0xD9) or 0xD0 <= marker <= 0xD7:
                    continue
                if i + 2 > length:
                    break
                seg_len = struct.unpack(">H", data[i:i + 2])[0]
                if seg_len < 2:
                    break
                if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6,
                              0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
                    if i + 7 <= length:
                        height, width = struct.unpack(">HH", data[i + 3:i + 7])
                        return int(width), int(height)
                    break
                i += seg_len
    except (struct.error, IndexError):
        pass
    return 0, 0


def list_types() -> list[str]:
    try:
        result = subprocess.run(
            ["wl-paste", "--list-types"],
            capture_output=True,
            timeout=2,
        )
    except (OSError, subprocess.TimeoutExpired):
        return []
    if result.returncode != 0:
        return []
    text = result.stdout.decode("utf-8", "replace")
    return [line.strip() for line in text.splitlines() if line.strip()]


def paste_type(mime: str) -> bytes:
    try:
        result = subprocess.run(
            ["wl-paste", "--no-newline", "--type", mime],
            capture_output=True,
            timeout=5,
        )
    except (OSError, subprocess.TimeoutExpired):
        return b""
    if result.returncode != 0:
        return b""
    return result.stdout


def choose_text_mime(types: list[str]) -> str:
    for candidate in TEXT_TYPES:
        if candidate in types:
            return "text/plain;charset=utf-8" if candidate in ("UTF8_STRING", "STRING") else candidate
    for candidate in types:
        if candidate.startswith("text/") or candidate in ("application/json", "application/xml"):
            return candidate
    return "text/plain;charset=utf-8"


def capture_data(data: bytes, types: list[str], settings: dict) -> None:
    if not data:
        return
    img_mime = detect_image_mime(data)
    if img_mime:
        capture_image(data, img_mime, settings)
        return
    if settings.get("captureImages", True) and not any(t in types for t in TEXT_TYPES):
        for candidate in types:
            if candidate in IMAGE_MIME.values():
                image_data = paste_type(candidate)
                if image_data:
                    capture_image(image_data, candidate, settings)
                    return
                break
    if len(data) > MAX_TEXT_BYTES or b"\x00" in data:
        return
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        return
    if not text.strip():
        return
    mime = choose_text_mime(types)
    now = int(time.time())
    digest = hashlib.sha256(data).hexdigest()
    conn = connect()
    try:
        row = conn.execute("SELECT id FROM items WHERE digest = ?", (digest,)).fetchone()
        if row is not None:
            conn.execute(
                "UPDATE items SET kind = 'text', mime = ?, content = ?, blob_file = NULL, "
                "preview = ?, size = ?, width = 0, height = 0, updated_at = ? WHERE id = ?",
                (
                    mime,
                    sqlite3.Binary(data),
                    summarize_text(text),
                    len(data),
                    now,
                    row["id"],
                ),
            )
        else:
            conn.execute(
                "INSERT INTO items (digest, kind, mime, content, blob_file, preview, "
                "size, width, height, pinned, created_at, updated_at) "
                "VALUES (?, 'text', ?, ?, NULL, ?, ?, 0, 0, 0, ?, ?)",
                (
                    digest,
                    mime,
                    sqlite3.Binary(data),
                    summarize_text(text),
                    len(data),
                    now,
                    now,
                ),
            )
        conn.commit()
        prune(conn, int(settings["maxItems"]))
        remove_orphan_blobs(conn)
    finally:
        conn.close()


def capture_image(data: bytes, mime: str, settings: dict) -> None:
    if not settings.get("captureImages", True):
        return
    if len(data) > MAX_IMAGE_BYTES:
        return
    now = int(time.time())
    digest = hashlib.sha256(data).hexdigest()
    ext = IMAGE_EXT.get(mime, ".img")
    blob_name = digest + ext
    width, height = image_dimensions(data, mime)
    blob_path = blobs_dir() / blob_name
    if not blob_path.exists():
        atomic_write(blob_path, data)
    conn = connect()
    try:
        row = conn.execute("SELECT id, blob_file FROM items WHERE digest = ?", (digest,)).fetchone()
        if row is not None:
            previous = row["blob_file"]
            conn.execute(
                "UPDATE items SET kind = 'image', mime = ?, content = NULL, blob_file = ?, "
                "preview = ?, size = ?, width = ?, height = ?, updated_at = ? WHERE id = ?",
                (
                    mime,
                    blob_name,
                    image_preview(mime, width, height, len(data)),
                    len(data),
                    width,
                    height,
                    now,
                    row["id"],
                ),
            )
            if previous and previous != blob_name:
                try:
                    (blobs_dir() / previous).unlink()
                except OSError:
                    pass
        else:
            conn.execute(
                "INSERT INTO items (digest, kind, mime, content, blob_file, preview, "
                "size, width, height, pinned, created_at, updated_at) "
                "VALUES (?, 'image', ?, NULL, ?, ?, ?, ?, ?, 0, ?, ?)",
                (
                    digest,
                    mime,
                    blob_name,
                    image_preview(mime, width, height, len(data)),
                    len(data),
                    width,
                    height,
                    now,
                    now,
                ),
            )
        conn.commit()
        prune(conn, int(settings["maxItems"]))
        remove_orphan_blobs(conn)
    finally:
        conn.close()


def cmd_capture(_args: argparse.Namespace) -> int:
    settings = load_settings()
    state = os.environ.get("CLIPBOARD_STATE")
    if state is not None:
        if state == "data":
            data = sys.stdin.buffer.read()
            if not data:
                return 0
            types = list_types()
            capture_data(data, types, settings)
        elif state == "sensitive":
            return 0
        return 0
    types = list_types()
    data = paste_type(choose_text_mime(types)) if types else b""
    if not data:
        try:
            result = subprocess.run(
                ["wl-paste", "--no-newline"],
                capture_output=True,
                timeout=5,
            )
            data = result.stdout if result.returncode == 0 else b""
        except (OSError, subprocess.TimeoutExpired):
            data = b""
    capture_data(data, types, settings)
    return 0


def row_metadata(row: sqlite3.Row, include_search: bool = False) -> dict:
    item = {
        "id": row["id"],
        "kind": row["kind"],
        "mime": row["mime"],
        "preview": row["preview"],
        "size": row["size"],
        "sizeLabel": format_size(row["size"]),
        "width": row["width"],
        "height": row["height"],
        "pinned": bool(row["pinned"]),
        "createdAt": row["created_at"],
        "updatedAt": row["updated_at"],
    }
    if row["kind"] == "image":
        item["path"] = str(blobs_dir() / row["blob_file"]) if row["blob_file"] else ""
    if include_search:
        terms = [row["preview"]]
        if row["kind"] == "image":
            terms.append("image")
            terms.append(row["mime"])
            if row["width"] and row["height"]:
                terms.append(f"{row['width']}x{row['height']}")
        elif row["content"]:
            terms.append(bytes(row["content"]).decode("utf-8", "replace")[:SEARCH_CHARS])
        item["search"] = " ".join(terms).lower()
    return item


def cmd_list(_args: argparse.Namespace) -> int:
    conn = connect()
    try:
        rows = conn.execute(
            "SELECT * FROM items ORDER BY pinned DESC, updated_at DESC, id DESC"
        ).fetchall()
        items = [row_metadata(row, include_search=True) for row in rows]
    finally:
        conn.close()
    print(json.dumps(items, ensure_ascii=False))
    return 0


def fetch_row(conn: sqlite3.Connection, item_id: int) -> sqlite3.Row | None:
    return conn.execute("SELECT * FROM items WHERE id = ?", (item_id,)).fetchone()


def cmd_show(args: argparse.Namespace) -> int:
    conn = connect()
    try:
        row = fetch_row(conn, args.id)
        if row is None:
            raise RuntimeError(f"clipboard item {args.id} not found")
        item = row_metadata(row)
        if row["kind"] == "text":
            text = bytes(row["content"] or b"").decode("utf-8", "replace")
            item["text"] = text[:SHOW_CHARS]
            item["textTruncated"] = len(text) > SHOW_CHARS
            item["charCount"] = len(text)
        else:
            if row["blob_file"]:
                item["path"] = str(blobs_dir() / row["blob_file"])
    finally:
        conn.close()
    print(json.dumps(item, ensure_ascii=False))
    return 0


def item_bytes(row: sqlite3.Row) -> bytes:
    if row["kind"] == "image":
        if not row["blob_file"]:
            raise RuntimeError("image blob missing")
        path = blobs_dir() / row["blob_file"]
        if not path.exists():
            raise RuntimeError("image blob missing")
        return path.read_bytes()
    return bytes(row["content"] or b"")


def cmd_copy(args: argparse.Namespace) -> int:
    conn = connect()
    try:
        row = fetch_row(conn, args.id)
        if row is None:
            raise RuntimeError(f"clipboard item {args.id} not found")
        data = item_bytes(row)
        mime = row["mime"]
        now = int(time.time())
        conn.execute("UPDATE items SET updated_at = ? WHERE id = ?", (now, row["id"]))
        conn.commit()
    finally:
        conn.close()
    try:
        result = subprocess.run(
            ["wl-copy", "--type", mime],
            input=data,
            timeout=10,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise RuntimeError(f"wl-copy failed: {exc}") from exc
    if result.returncode != 0:
        raise RuntimeError("wl-copy failed")
    print(json.dumps({"ok": True, "id": args.id}))
    return 0


def cmd_pin(args: argparse.Namespace) -> int:
    value = 1 if args.value else 0
    conn = connect()
    try:
        cur = conn.execute("UPDATE items SET pinned = ? WHERE id = ?", (value, args.id))
        if cur.rowcount == 0:
            raise RuntimeError(f"clipboard item {args.id} not found")
        conn.commit()
    finally:
        conn.close()
    print(json.dumps({"ok": True, "id": args.id, "pinned": bool(value)}))
    return 0


def cmd_delete(args: argparse.Namespace) -> int:
    conn = connect()
    try:
        cur = conn.execute("DELETE FROM items WHERE id = ?", (args.id,))
        if cur.rowcount == 0:
            raise RuntimeError(f"clipboard item {args.id} not found")
        conn.commit()
        remove_orphan_blobs(conn)
    finally:
        conn.close()
    print(json.dumps({"ok": True}))
    return 0


def cmd_clear(_args: argparse.Namespace) -> int:
    settings = load_settings()
    conn = connect()
    try:
        if settings["clearKeepsPinned"]:
            conn.execute("DELETE FROM items WHERE pinned = 0")
        else:
            conn.execute("DELETE FROM items")
        conn.commit()
        remove_orphan_blobs(conn)
    finally:
        conn.close()
    print(json.dumps({"ok": True}))
    return 0


def cmd_config(args: argparse.Namespace) -> int:
    settings = load_settings()
    if args.action == "set":
        if not args.key or args.value is None:
            raise RuntimeError("config set needs KEY VALUE")
        key = args.key
        if key in BOOL_KEYS:
            settings[key] = parse_bool(args.value)
        elif key == "maxItems":
            try:
                value = int(args.value)
            except ValueError as exc:
                raise RuntimeError("maxItems must be an integer") from exc
            if value < MIN_ITEMS or value > MAX_ITEMS:
                raise RuntimeError(f"maxItems must be between {MIN_ITEMS} and {MAX_ITEMS}")
            settings[key] = value
        else:
            raise RuntimeError(f"unknown setting: {key}")
        save_settings(settings)
        if key == "maxItems":
            conn = connect()
            try:
                prune(conn, settings["maxItems"])
            finally:
                conn.close()
    print(json.dumps(settings_payload(settings), ensure_ascii=False))
    return 0


class Parser(argparse.ArgumentParser):
    def error(self, message: str) -> None:
        print(message, file=sys.stderr)
        raise SystemExit(2)


def build_parser() -> Parser:
    parser = Parser(prog="clipboard-store.py")
    sub = parser.add_subparsers(dest="command", required=True, parser_class=Parser)

    sub.add_parser("capture").set_defaults(func=cmd_capture)
    sub.add_parser("list").set_defaults(func=cmd_list)
    sub.add_parser("clear").set_defaults(func=cmd_clear)

    show = sub.add_parser("show")
    show.add_argument("id", type=int)
    show.set_defaults(func=cmd_show)

    copy = sub.add_parser("copy")
    copy.add_argument("id", type=int)
    copy.set_defaults(func=cmd_copy)

    pin = sub.add_parser("pin")
    pin.add_argument("id", type=int)
    pin.add_argument("value", type=int, choices=(0, 1))
    pin.set_defaults(func=cmd_pin)

    delete = sub.add_parser("delete")
    delete.add_argument("id", type=int)
    delete.set_defaults(func=cmd_delete)

    config = sub.add_parser("config")
    config.add_argument("action", nargs="?", choices=("set",))
    config.add_argument("key", nargs="?")
    config.add_argument("value", nargs="?")
    config.set_defaults(func=cmd_config)
    return parser


def main(argv: list[str] | None = None) -> int:
    os.umask(0o077)
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        return args.func(args)
    except (RuntimeError, OSError, sqlite3.Error) as exc:
        print(str(exc), file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
