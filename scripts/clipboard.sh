#!/usr/bin/env bash
# Clipboard history watcher for the Skyrim shell. History, settings and
# image blobs live in clipboard-store.py; this wrapper is the autostart entry
# point and compatibility CLI used by the session.
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
STORE="$DIR/clipboard-store.py"

case "${1:-}" in
watch)
    command -v wl-paste >/dev/null 2>&1 || exit 1
    exec wl-paste --watch python3 "$STORE" capture
    ;;
store)
    command -v wl-paste >/dev/null 2>&1 || exit 1
    exec python3 "$STORE" capture
    ;;
clear)
    python3 "$STORE" clear >/dev/null
    command -v notify-send >/dev/null 2>&1 && notify-send -a "The Hold" "CLIPBOARD" "History cleared"
    ;;
*)
    echo "usage: $0 [watch|store|clear]" >&2
    exit 2
    ;;
esac
