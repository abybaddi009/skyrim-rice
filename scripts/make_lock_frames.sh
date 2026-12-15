#!/usr/bin/env bash
# Extract 1 fps lock frames from the bundled Skyrim live wallpaper.
# Quickshell LockController cycles one frame per second (0.5 s crossfade).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VIDEO="${1:-$ROOT/assets/Skyrim Final Hd Live Wallpaper_1080p.mp4}"
OUT="${2:-$HOME/.config/skyrim-rice/lockframes}"

[ -f "$VIDEO" ] || { echo "missing video: $VIDEO" >&2; exit 1; }
command -v ffmpeg >/dev/null 2>&1 || { echo "ffmpeg is required to build the lock frames" >&2; exit 1; }

mkdir -p "$OUT"
find "$OUT" -maxdepth 1 -type f -name '*.jpg' -delete
ffmpeg -hide_banner -loglevel error -y -i "$VIDEO" \
    -vf "fps=1,scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080" \
    -q:v 3 "$OUT/%03d.jpg"
echo "wrote $(find "$OUT" -maxdepth 1 -type f -name '*.jpg' | wc -l) frames to $OUT"
