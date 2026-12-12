#!/usr/bin/env bash
# Rofi script mode: pick a wallpaper for the current session.
#
# One-off: picking a wallpaper opens a fill menu (cover/contain/tile/fill),
# sets it through hyprpaper, and does not touch the hold map, so the next
# workspace change restores the hold's scene.
set -u

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
WALLPAPERS="$CONFIG_HOME/hypr/wallpapers"
HOLDS="$CONFIG_HOME/hypr/holds.json"

# Selection: rofi re-runs the script with the row's info field as ROFI_INFO.
if [ "${ROFI_RETV:-0}" -ne 0 ]; then
    [ -n "${ROFI_INFO:-}" ] || exit 0
    fill=$("$CONFIG_HOME/rofi/scripts/rofi-x11.sh" -dmenu -i -p 'FILL' \
        -mesg 'COVER crops to fill · CONTAIN fits inside · TILE repeats · FILL stretches' \
        -no-custom -selected-row 0 <<'EOF'
cover
contain
tile
fill
EOF
    ) || exit 0
    case "$fill" in
        cover|contain|tile|fill) ;;
        *) exit 0 ;;
    esac
    if ! hyprctl hyprpaper wallpaper ",$ROFI_INFO,$fill" >/dev/null 2>&1; then
        notify-send "Wallpaper" "hyprpaper refused $ROFI_INFO ($fill)" 2>/dev/null || true
    fi
    exit 0
fi

[ -d "$WALLPAPERS" ] || { printf 'NO WALLPAPERS\n'; exit 0; }

declare -A hold_of=()
order=()
if [ -f "$HOLDS" ]; then
    while IFS=$'\t' read -r scene hold; do
        [ -n "$scene" ] || continue
        hold_of["$scene"]="$hold"
        order+=("$scene")
    done < <(jq -r '.[] | "\(.scene)\t\(.hold)"' "$HOLDS" 2>/dev/null)
fi

THUMBS="${XDG_CACHE_HOME:-$HOME/.cache}/skyrim-rice/wallpaper-thumbs"
mkdir -p "$THUMBS" 2>/dev/null || true

print_row() {
    local scene="$1" path="$2" label thumb
    label="$scene"
    [ -n "${hold_of[$scene]:-}" ] && label="${hold_of[$scene]} · $scene"
    thumb="$THUMBS/$scene.jpg"
    if [ ! -f "$thumb" ] || [ "$path" -nt "$thumb" ]; then
        command -v ffmpeg >/dev/null 2>&1 &&
            ffmpeg -y -loglevel error -i "$path" -vf "scale=320:-2" \
                -frames:v 1 "$thumb" 2>/dev/null || true
    fi
    if [ -f "$thumb" ]; then
        printf '%s\0icon\x1f%s\0info\x1f%s\n' "$label" "$thumb" "$path"
    else
        printf '%s\0info\x1f%s\n' "$label" "$path"
    fi
}

# Known scenes in hold order, then any wallpaper missing from holds.json.
for scene in "${order[@]}"; do
    path="$WALLPAPERS/$scene.png"
    [ -f "$path" ] && print_row "$scene" "$path"
done

for path in "$WALLPAPERS"/*.png; do
    [ -e "$path" ] || continue
    scene=$(basename "$path" .png)
    [ -n "${hold_of[$scene]:-}" ] && continue
    print_row "$scene" "$path"
done
