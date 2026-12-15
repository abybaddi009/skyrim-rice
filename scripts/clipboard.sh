#!/usr/bin/env bash
# Clipboard history store/clear/watch for autostart and the Quickshell
# journal (which reads `cliphist list` directly). Requires cliphist +
# wl-clipboard.
set -euo pipefail

case "${1:-}" in
    clear)
        command -v cliphist >/dev/null 2>&1 || exit 1
        cliphist wipe
        command -v notify-send >/dev/null 2>&1 && notify-send -a "The Hold" "CLIPBOARD" "History cleared"
        ;;
    store)
        command -v cliphist >/dev/null 2>&1 || exit 1
        cliphist store
        ;;
    watch)
        command -v wl-paste >/dev/null 2>&1 || exit 1
        command -v cliphist >/dev/null 2>&1 || exit 1
        exec wl-paste --watch cliphist store
        ;;
    *)
        echo "usage: $0 [watch|store|clear]" >&2
        exit 2
        ;;
esac
