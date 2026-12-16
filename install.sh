#!/usr/bin/env bash
# SKYRIM RICE installer - copies the realistic dotfile theme into $HOME.
# Nothing is installed system-wide.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
FONTS="${XDG_DATA_HOME:-$HOME/.local/share}/fonts"
ICONS="${XDG_DATA_HOME:-$HOME/.local/share}/icons"
STORE="$CONFIG/skyrim-rice"
FONT_CONFIG="$CONFIG/wezterm/font.lua"
TABBAR_CONFIG="$CONFIG/wezterm/tabbar.lua"
WEZTERM_ASSETS="$ROOT/assets/wezterm"
DEFAULT_SEPARATOR="rule"
DEFAULT_STYLE="flat"
DEFAULT_PLACEMENT="top"

FONT_CHOICE=""
PICK_FONT=0
SEPARATOR_CHOICE=""
STYLE_CHOICE=""
PLACEMENT_CHOICE=""
PICK_TABBAR=0

usage() {
    cat <<'EOF'
usage: ./install.sh [OPTIONS]

A plain interactive install asks for the terminal font and tab bar; saved
values are the defaults. Without a terminal it keeps the saved choices.

  --font FAMILY           Use FAMILY for the terminal and save it
  --font-pick             Choose the font interactively
  --tabbar-separator NAME Use NAME as the tab bar separator and save it
  --tabbar-style NAME     Use NAME as the tab bar style and save it
  --tabbar-placement NAME Use NAME as the tab bar placement (top, bottom)
  --tabbar-pick           Choose the separator, style and placement interactively
  --tabbar-list           Print the separators, styles and placements with previews

Saved font and tab bar values are the defaults; explicit flags skip their picker.
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --font)
            [ $# -ge 2 ] || { usage >&2; exit 2; }
            FONT_CHOICE="$2"; shift 2 ;;
        --font=*) FONT_CHOICE="${1#*=}"; shift ;;
        --font-pick) PICK_FONT=1; shift ;;
        --tabbar-separator)
            [ $# -ge 2 ] || { usage >&2; exit 2; }
            SEPARATOR_CHOICE="$2"; shift 2 ;;
        --tabbar-separator=*) SEPARATOR_CHOICE="${1#*=}"; shift ;;
        --tabbar-style)
            [ $# -ge 2 ] || { usage >&2; exit 2; }
            STYLE_CHOICE="$2"; shift 2 ;;
        --tabbar-style=*) STYLE_CHOICE="${1#*=}"; shift ;;
        --tabbar-placement)
            [ $# -ge 2 ] || { usage >&2; exit 2; }
            PLACEMENT_CHOICE="$2"; shift 2 ;;
        --tabbar-placement=*) PLACEMENT_CHOICE="${1#*=}"; shift ;;
        --tabbar-pick) PICK_TABBAR=1; shift ;;
        --tabbar-list) LIST_TABBAR=1; shift ;;
        -h | --help) usage; exit 0 ;;
        *) printf 'Unknown option: %s\n\n' "$1" >&2; usage >&2; exit 2 ;;
    esac
done
say() { printf '\033[1;38;5;179m==>\033[0m %s\n' "$*"; }

# ---------------------------------------------------------------------------
# WezTerm personalisation
# ---------------------------------------------------------------------------
# The machine-local choice is a real file, never a repo file: font.lua holds
# `return "Family"`, tabbar.lua holds `return { separator=..., style=... }`.
# assets/wezterm/tabbar_themes.lua is the single source of truth for both the
# engine and this picker, so parse it instead of duplicating the tables.

list_fonts() {
    local tmp out
    if command -v wezterm >/dev/null 2>&1; then
        tmp=$(mktemp "${TMPDIR:-/tmp}/skyrim-fonts.XXXXXX") || return 1
        printf 'return {}\n' > "$tmp"
        out=$(wezterm --config-file "$tmp" ls-fonts --list-system 2>/dev/null |
            sed -nE \
                -e 's/.*wezterm\.font\("([^"]+)".*/\1/p' \
                -e 's/.*\{family="([^"]+)".*/\1/p' \
                -e 's/^[[:space:]]*"([^"]+)",[[:space:]]*$/\1/p' |
            sort -u) || true
        rm -f "$tmp"
        if [ -n "$out" ]; then
            printf '%s\n' "$out"
            return 0
        fi
    fi
    if command -v fc-list >/dev/null 2>&1; then
        out=$(fc-list : family 2>/dev/null | tr ',' '\n' |
            sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | sort -u) || true
        if [ -n "$out" ]; then
            printf '%s\n' "$out"
            return 0
        fi
    fi
    return 1
}

lua_quote() {
    local value=$1
    value=${value//\\/\\\\}
    value=${value//\"/\\\"}
    printf '"%s"' "$value"
}

pick_font() {
    local fonts filtered choice count i default=${1:-}
    if ! fonts=$(list_fonts); then
        printf 'No font list available; type a font family name (blank to skip): ' >&2
        IFS= read -r choice || return 1
        [ -n "$choice" ] || return 1
        printf '%s\n' "$choice"
        return 0
    fi

    if command -v fzf >/dev/null 2>&1; then
        choice=$(printf '%s\n' "$fonts" |
            fzf --height=60% --reverse --query "$default" --prompt='Terminal font> ') || return 1
        [ -n "$choice" ] || return 1
        printf '%s\n' "$choice"
        return 0
    fi

    # Without fzf, keep the menu to likely monospace families.
    filtered=$(printf '%s\n' "$fonts" |
        grep -Ei 'mono|nerd|code|term|fixed|hack|fira|jetbrains|victor|menlo|monaco|courier|consol|iosevka|ubuntu' || true)
    if [ -n "$filtered" ]; then
        fonts=$filtered
    fi
    count=$(printf '%s\n' "$fonts" | wc -l | tr -d '[:space:]')

    printf 'Available fonts (install fzf for a searchable picker):\n' >&2
    i=0
    while IFS= read -r choice; do
        i=$((i + 1))
        printf '  %3d) %s\n' "$i" "$choice" >&2
    done <<< "$fonts"
    while :; do
        printf 'Select font [1-%d, blank to skip]: ' "$count" >&2
        IFS= read -r choice || return 1
        [ -n "$choice" ] || return 1
        if [[ $choice =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le "$count" ]; then
            printf '%s\n' "$fonts" | sed -n "${choice}p"
            return 0
        fi
        printf 'Invalid selection.\n' >&2
    done
}

install_font() {
    local font=$FONT_CHOICE saved=""
    if [ -e "$FONT_CONFIG" ]; then
        saved=$(sed -n 's/^return "\(.*\)"$/\1/p' "$FONT_CONFIG" | sed -n '1p')
        [ -n "$saved" ] && printf '  font    existing %s\n' "$saved"
    fi

    if [ -z "$font" ]; then
        if [ "$PICK_FONT" -eq 1 ] && { [ ! -t 0 ] || [ ! -t 1 ]; }; then
            printf 'error: --font-pick needs a terminal; use --font FAMILY\n' >&2
            exit 2
        fi
        if [ "$PICK_FONT" -eq 1 ] || { [ -t 0 ] && [ -t 1 ]; }; then
            if ! font=$(pick_font "$saved"); then
                printf '  font    unchanged\n'
                return 0
            fi
        else
            printf '  note    no font selected; use --font FAMILY or --font-pick in a terminal\n'
            return 0
        fi
    fi

    mkdir -p "$CONFIG/wezterm"
    printf 'return %s\n' "$(lua_quote "$font")" > "$FONT_CONFIG"
    printf '  font    %s\n' "$font"
}

tabbar_data() {
    awk '
        BEGIN { section = ""; FS = "\"" }
        /^[[:space:]]*separators = \{/ { section = "S"; next }
        /^[[:space:]]*styles = \{/ { section = "Y"; next }
        /^[[:space:]]*placements = \{/ { section = "P"; next }
        /^[[:space:]]*legacy = \{/ { section = "L"; next }
        section != "" && /^[[:space:]]*[a-z][a-z-]* = \{/ {
            name = $1
            sub(/^[[:space:]]*/, "", name)
            sub(/ = \{.*/, "", name)
            if (section == "S") {
                glyph = $4
                sub(/\\u\{/, "", glyph)
                sub(/\}.*/, "", glyph)
                print "S|" name "|" $2 "|" glyph "|" ($0 ~ /line = true/ ? 1 : 0)
            } else if (section == "Y") {
                shade = $3
                sub(/.*shade = /, "", shade)
                sub(/,.*/, "", shade)
                print "Y|" name "|" $2 "|" sprintf("%d", shade * 1000 + 0.5) "|" \
                    ($4 == "" ? "block" : $4)
            } else if (section == "P") {
                print "P|" name "|" $2
            } else if (section == "L") {
                print "L|" name "|" $2 "|" $4
            }
            next
        }
    ' "$WEZTERM_ASSETS/tabbar_themes.lua"
}

tabbar_field() {
    tabbar_data | awk -F'|' -v s="$1" -v n="$2" -v f="$3" \
        '$1 == s && $2 == n { print $f; exit }'
}

list_separators() { tabbar_data | awk -F'|' '$1 == "S" { print $2 "|" $3 }'; }
list_styles() { tabbar_data | awk -F'|' '$1 == "Y" { print $2 "|" $3 }'; }
list_placements() { tabbar_data | awk -F'|' '$1 == "P" { print $2 "|" $3 }'; }

separator_known() { [ -n "$(tabbar_field S "$1" 2)" ]; }
style_known() { [ -n "$(tabbar_field Y "$1" 2)" ]; }
placement_known() { [ -n "$(tabbar_field P "$1" 2)" ]; }

# tabbar_themes.lua stores glyphs as \u{...} escapes; encode the code point to
# UTF-8 bytes here so the preview does not depend on bash's escape support.
glyph_bytes() {
    local cp out
    [ -n "$1" ] || return 0
    cp=$((16#$1))
    if [ "$cp" -lt 128 ]; then
        out=$(printf '\\x%02x' "$cp")
    elif [ "$cp" -lt 2048 ]; then
        out=$(printf '\\x%02x\\x%02x' $((0xC0 | cp >> 6)) $((0x80 | cp & 0x3F)))
    else
        out=$(printf '\\x%02x\\x%02x\\x%02x' \
            $((0xE0 | cp >> 12)) $((0x80 | cp >> 6 & 0x3F)) $((0x80 | cp & 0x3F)))
    fi
    printf '%b' "$out"
}

# The same sRGB blend the engine uses for the fills, in integer per-mille.
blend_colours() {
    local r g b tr tg tb
    IFS=';' read -r r g b <<< "$1"
    IFS=';' read -r tr tg tb <<< "$2"
    printf '%d;%d;%d' \
        $(((r * (1000 - $3) + tr * $3 + 500) / 1000)) \
        $(((g * (1000 - $3) + tg * $3 + 500) / 1000)) \
        $(((b * (1000 - $3) + tb * $3 + 500) / 1000))
}

# Render one separator/style pair as an ANSI strip: two inactive tabs and the
# active tab, in the chosen theme's Skyrim palette.
preview_cell() {
    [ -n "$4" ] || return 0
    printf '\033[48;2;%sm\033[38;2;%sm%s%s\033[0m' "$1" "$2" "$3" "$4"
}

tabbar_preview() {
    local sep=${1:-$DEFAULT_SEPARATOR} style=${2:-$DEFAULT_STYLE}
    separator_known "$sep" || return 1
    style_known "$style" || return 1

    local bar='10;18;24' fg='230;220;203' accent active_fg
    accent='201;168;106' active_fg='10;18;24'
    local muted rule alt permille glyph line active
    local t1_bg t2_bg t3_bg t3_fg t3_attr
    local s1_bg s1_fg s1_glyph s2_bg s2_fg s2_glyph s3_bg s3_fg s3_glyph

    muted=$(blend_colours "$fg" "$bar" 180)
    rule=$(blend_colours "$bar" "$fg" 500)
    permille=$(tabbar_field Y "$style" 4)
    active=$(tabbar_field Y "$style" 5)
    alt=$bar
    if [ "$permille" -gt 0 ]; then
        alt=$(blend_colours "$bar" "$fg" "$permille")
    fi

    glyph=$(glyph_bytes "$(tabbar_field S "$sep" 4)")
    line=$(tabbar_field S "$sep" 5)

    t1_bg=$bar t2_bg=$alt t3_bg=$accent t3_fg=$active_fg t3_attr=$'\033[1m'
    if [ "$active" = underline ]; then
        t3_bg=$bar t3_fg=$accent t3_attr=$'\033[1;4m'
    fi

    # The separator cell takes the next tab's fill and the glyph the current
    # tab's fill; the thin rule uses the rule colour instead.
    s1_bg=$t2_bg s1_fg=$t1_bg s1_glyph=$glyph
    s2_bg=$t3_bg s2_fg=$t2_bg s2_glyph=$glyph
    s3_bg=$bar s3_fg=$t3_bg s3_glyph=$glyph
    if [ "$line" = 1 ]; then
        s1_fg=$rule s2_fg=$rule s3_fg=$rule
    fi

    preview_cell "$t1_bg" "$muted" "" " 1: first "
    preview_cell "$s1_bg" "$s1_fg" "" "$s1_glyph"
    preview_cell "$t2_bg" "$muted" "" " 2: second "
    preview_cell "$s2_bg" "$s2_fg" "" "$s2_glyph"
    preview_cell "$t3_bg" "$t3_fg" "$t3_attr" " 3: active "
    preview_cell "$s3_bg" "$s3_fg" "" "$s3_glyph"
    printf '\n'
}

list_tabbar_choices() {
    local name desc
    printf 'Separators:\n'
    while IFS='|' read -r name desc; do
        printf '%s  %s\n' "$name" "$desc"
        tabbar_preview "$name" "$DEFAULT_STYLE"
        printf '\n'
    done < <(list_separators)
    printf 'Styles (shown with the %s separator):\n' "$DEFAULT_SEPARATOR"
    while IFS='|' read -r name desc; do
        printf '%s  %s\n' "$name" "$desc"
        tabbar_preview "$DEFAULT_SEPARATOR" "$name"
        printf '\n'
    done < <(list_styles)
    printf "Placements (WezTerm's built-in tab bar has top and bottom only):\n"
    while IFS='|' read -r name desc; do
        printf '%s  %s\n' "$name" "$desc"
    done < <(list_placements)
}

# Arrow-key picker: the preview strip is redrawn under the list every time
# the selection moves. fzf cannot style a preview command's output, so the
# tab bar pickers stay on the terminal.
pick_tui() {
    local title=$1 default=$2 preview=$3 entries=$4 companion=${5:-}
    local name desc i sel=0 count height key rest
    local -a names=()
    local -a descs=()
    [ -n "$entries" ] || return 1
    while IFS='|' read -r name desc; do
        names[${#names[@]}]=$name
        descs[${#descs[@]}]=$desc
    done <<< "$entries"
    count=${#names[@]}
    height=$((count + 3))
    for i in "${!names[@]}"; do
        if [ "${names[$i]}" = "$default" ]; then
            sel=$i
        fi
    done

    draw() {
        local idx
        printf '%s  (up/down move, enter select, q cancel)\n' "$title" >&2
        for idx in "${!names[@]}"; do
            if [ "$idx" -eq "$sel" ]; then
                printf '> %-10s %s\n' "${names[$idx]}" "${descs[$idx]}" >&2
            else
                printf '  %-10s %s\n' "${names[$idx]}" "${descs[$idx]}" >&2
            fi
        done
        printf 'Preview:\n' >&2
        "$preview" "${names[$sel]}" "$companion" >&2
    }

    printf '\033[?25l' >&2
    draw
    while :; do
        if ! IFS= read -rsn1 key; then
            printf '\033[?25h' >&2
            return 1
        fi
        case $key in
            $'\033')
                rest=""
                IFS= read -rsn2 -t 1 rest || true
                case $rest in
                    '[A' | 'OA') sel=$(((sel + count - 1) % count)) ;;
                    '[B' | 'OB') sel=$(((sel + 1) % count)) ;;
                    *)
                        printf '\033[?25h' >&2
                        return 1
                        ;;
                esac
                ;;
            '' | $'\r' | $'\n') break ;;
            k | K) sel=$(((sel + count - 1) % count)) ;;
            j | J) sel=$(((sel + 1) % count)) ;;
            q | Q)
                printf '\033[?25h' >&2
                return 1
                ;;
            *) continue ;;
        esac
        printf '\033[%dA\033[J' "$height" >&2
        draw
    done
    printf '\033[?25h' >&2
    printf '%s\n' "${names[$sel]}"
}

# Numbered fallback for piped stdin: previews are listed inline and one line
# is read per question.
pick_numbered() {
    local title=$1 default=$2 entries=$3 preview=$4 companion=${5:-}
    local choice count i name desc
    count=$(printf '%s\n' "$entries" | wc -l | tr -d '[:space:]')
    printf '%s:\n' "$title" >&2
    i=0
    while IFS='|' read -r name desc; do
        i=$((i + 1))
        printf '  %3d) %-10s %s\n' "$i" "$name" "$desc" >&2
        printf '       ' >&2
        "$preview" "$name" "$companion" >&2
    done <<< "$entries"
    while :; do
        printf 'Select %s [1-%d, blank for %s]: ' "$title" "$count" "$default" >&2
        IFS= read -r choice || return 1
        if [ -z "$choice" ]; then
            printf '%s\n' "$default"
            return 0
        fi
        if [[ $choice =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le "$count" ]; then
            printf '%s\n' "$entries" | sed -n "${choice}p" | cut -d'|' -f1
            return 0
        fi
        printf 'Invalid selection.\n' >&2
    done
}

# The caller captures stdout through a command substitution, so only stdin
# decides whether the picker can read keys.
pick_list() {
    local title=$1 default=$2 entries=$3 preview=$4 companion=${5:-}
    [ -n "$entries" ] || return 1
    if [ -t 0 ]; then
        pick_tui "$title" "$default" "$preview" "$entries" "$companion"
    else
        pick_numbered "$title" "$default" "$entries" "$preview" "$companion"
    fi
}

separator_preview() { tabbar_preview "$1" "${2:-$DEFAULT_STYLE}"; }
style_preview() { tabbar_preview "${2:-$DEFAULT_SEPARATOR}" "$1"; }
placement_preview() { printf 'tabbar %s\n' "$1"; }

pick_separator() { pick_list "Tab bar separator" "$1" "$(list_separators)" separator_preview "$2"; }
pick_style() { pick_list "Tab bar style" "$1" "$(list_styles)" style_preview "$2"; }
pick_placement() { pick_list "Tab bar placement" "$1" "$(list_placements)" placement_preview; }

pick_tabbar() {
    local sep=$1 style=$2 place=$3 force=${4:-0}
    # Each picker is independent: a cancel (q/Esc) keeps that value and still
    # asks the next one, so the placement step cannot be skipped by the
    # separator or style picker returning non-zero.
    if [ "$force" -eq 1 ] || [ -z "$sep" ]; then
        sep=$(pick_separator "${sep:-$DEFAULT_SEPARATOR}" "$style") || sep=${sep:-$DEFAULT_SEPARATOR}
    fi
    if [ "$force" -eq 1 ] || [ -z "$style" ]; then
        style=$(pick_style "${style:-$DEFAULT_STYLE}" "$sep") || style=${style:-$DEFAULT_STYLE}
    fi
    if [ "$force" -eq 1 ] || [ -z "$place" ]; then
        place=$(pick_placement "${place:-$DEFAULT_PLACEMENT}") || place=${place:-$DEFAULT_PLACEMENT}
    fi
    printf '%s\n%s\n%s\n' "$sep" "$style" "$place"
}

# The saved selection: a table written by this installer, or a single theme
# name from an older install mapped through the legacy table.
read_tabbar() {
    local sep style place legacy mapped
    [ -e "$TABBAR_CONFIG" ] || return 1
    sep=$(sed -n 's/.*separator *= *"\([^"]*\)".*/\1/p' "$TABBAR_CONFIG" | sed -n '1p')
    style=$(sed -n 's/.*style *= *"\([^"]*\)".*/\1/p' "$TABBAR_CONFIG" | sed -n '1p')
    place=$(sed -n 's/.*placement *= *"\([^"]*\)".*/\1/p' "$TABBAR_CONFIG" | sed -n '1p')
    if [ -n "$sep" ] && [ -n "$style" ]; then
        printf '%s|%s|%s\n' "$sep" "$style" "${place:-$DEFAULT_PLACEMENT}"
        return 0
    fi
    legacy=$(sed -n 's/^return "\([^"]*\)"$/\1/p' "$TABBAR_CONFIG" | sed -n '1p')
    [ -n "$legacy" ] || return 1
    mapped=$(tabbar_data |
        awk -F'|' -v n="$legacy" '$1 == "L" && $2 == n { print $3 "|" $4; exit }')
    [ -n "$mapped" ] || return 1
    printf '%s|%s\n' "$mapped" "${place:-$DEFAULT_PLACEMENT}"
}

install_tabbar() {
    local sep=$SEPARATOR_CHOICE style=$STYLE_CHOICE place=$PLACEMENT_CHOICE stored picked rest
    local explicit=0 force=0

    if [ -n "$sep" ] && ! separator_known "$sep"; then
        printf 'error: unknown tab bar separator %s (choose: %s)\n' "$sep" \
            "$(list_separators | cut -d'|' -f1 | paste -sd, -)" >&2
        exit 2
    fi
    if [ -n "$style" ] && ! style_known "$style"; then
        printf 'error: unknown tab bar style %s (choose: %s)\n' "$style" \
            "$(list_styles | cut -d'|' -f1 | paste -sd, -)" >&2
        exit 2
    fi
    if [ -n "$place" ] && ! placement_known "$place"; then
        printf 'error: unknown tab bar placement %s (choose: %s)\n' "$place" \
            "$(list_placements | cut -d'|' -f1 | paste -sd, -)" >&2
        exit 2
    fi

    if [ -z "$sep" ] || [ -z "$style" ] || [ -z "$place" ]; then
        if stored=$(read_tabbar); then
            sep=${sep:-${stored%%|*}}
            rest=${stored#*|}
            style=${style:-${rest%%|*}}
            place=${place:-${rest#*|}}
        elif [ -e "$TABBAR_CONFIG" ]; then
            printf 'WARN    cannot read %s; leaving it untouched\n' "$TABBAR_CONFIG" >&2
            return 0
        fi
    fi

    # A plain interactive install asks for all three, with the saved values as
    # the defaults. Explicit --tabbar-* flags skip the picker.
    if [ -n "$SEPARATOR_CHOICE" ] || [ -n "$STYLE_CHOICE" ] || [ -n "$PLACEMENT_CHOICE" ]; then
        explicit=1
    fi
    if [ "$PICK_TABBAR" -eq 1 ] || { [ "$explicit" -eq 0 ] && [ -t 0 ] && [ -t 1 ]; }; then
        force=1
    fi

    # --tabbar-pick always asks; a missing selection asks on first install.
    if [ "$force" -eq 1 ] || [ -z "$sep" ] || [ -z "$style" ] || [ -z "$place" ]; then
        if [ "$PICK_TABBAR" -eq 1 ] && { [ ! -t 0 ] || [ ! -t 1 ]; }; then
            printf 'error: --tabbar-pick needs a terminal; use --tabbar-separator/--tabbar-style/--tabbar-placement\n' >&2
            exit 2
        fi
        if [ "$force" -eq 1 ] || { [ -t 0 ] && [ -t 1 ]; }; then
            if ! picked=$(pick_tabbar "$sep" "$style" "$place" "$force"); then
                printf '  tabbar  unchanged\n'
                return 0
            fi
            sep=${picked%%$'\n'*}
            rest=${picked#*$'\n'}
            style=${rest%%$'\n'*}
            place=${rest#*$'\n'}
        else
            sep=${sep:-$DEFAULT_SEPARATOR}
            style=${style:-$DEFAULT_STYLE}
            place=${place:-$DEFAULT_PLACEMENT}
        fi
    fi

    mkdir -p "$CONFIG/wezterm"
    printf 'return { separator = %s, style = %s, placement = %s }\n' \
        "$(lua_quote "$sep")" "$(lua_quote "$style")" "$(lua_quote "$place")" > "$TABBAR_CONFIG"
    printf '  tabbar  %s separator, %s style, %s\n' "$sep" "$style" "$place"
}

if [ "${LIST_TABBAR:-0}" -eq 1 ]; then
    list_tabbar_choices
    exit 0
fi

if [ -n "$SEPARATOR_CHOICE" ] && ! separator_known "$SEPARATOR_CHOICE"; then
    printf 'error: unknown tab bar separator %s (choose: %s)\n' "$SEPARATOR_CHOICE" \
        "$(list_separators | cut -d'|' -f1 | paste -sd, -)" >&2
    exit 2
fi
if [ -n "$STYLE_CHOICE" ] && ! style_known "$STYLE_CHOICE"; then
    printf 'error: unknown tab bar style %s (choose: %s)\n' "$STYLE_CHOICE" \
        "$(list_styles | cut -d'|' -f1 | paste -sd, -)" >&2
    exit 2
fi

say "Installing the Skyrim rice theme into $CONFIG"
mkdir -p "$CONFIG" "$FONTS"

# Keep an installed copy so helper assets work without the repo.
mkdir -p "$STORE/themes"
rm -rf "$STORE/themes/realistic" "$STORE/themes/pixel"
cp -a "$ROOT/themes/realistic" "$STORE/themes/"
rm -f "$STORE/switch-theme.sh" "$STORE/theme"
rm -rf "$ICONS/skyrim-pixel"

# font.lua and tabbar.lua are machine-local choices, not theme data; the
# config copy below wipes the wezterm directory, so keep them across the swap.
wezterm_local="$(mktemp -d)"
for f in font.lua tabbar.lua; do
    if [ -f "$CONFIG/wezterm/$f" ]; then
        cp -a "$CONFIG/wezterm/$f" "$wezterm_local/"
    fi
done

# Remove the retired shell stacks from earlier installs before copying the
# Quickshell-era config directories.
rm -rf "$CONFIG/rofi" "$CONFIG/waybar" "$CONFIG/swaync" \
       "$CONFIG/control-center" "$CONFIG/connect-dialog"
rm -f "$CONFIG/hypr/hyprlock.conf"

for dir in hypr quickshell wezterm gtk-3.0 gtk-4.0 qt5ct qt6ct; do
    rm -rf "$CONFIG/$dir"
    cp -a "$ROOT/themes/realistic/.config/$dir" "$CONFIG/$dir"
done

# GTK prefers GSettings over settings.ini when the schema is present; write
# the icon theme there too or an old GNOME value keeps winning.
if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark' 2>/dev/null || true
fi

# KDE apps (Dolphin) read kdeglobals; the Qt palette alone leaves their item
# views on the light Breeze colors.
cp "$ROOT/themes/realistic/.config/kdeglobals" "$CONFIG/kdeglobals"

# mako is obsolete; drop its old config if present.
rm -rf "$CONFIG/mako"

sed -i "s|\$HOME/.config|$CONFIG|g" "$CONFIG/qt5ct/qt5ct.conf" "$CONFIG/qt6ct/qt6ct.conf"

say "Installing the WezTerm engine"
mkdir -p "$CONFIG/wezterm"
cp "$WEZTERM_ASSETS/engine.lua" "$WEZTERM_ASSETS/tabbar_themes.lua" "$CONFIG/wezterm/"

# Restore the machine-local type and tab bar choices the theme copy removed.
for f in font.lua tabbar.lua; do
    if [ -f "$wezterm_local/$f" ]; then
        cp -a "$wezterm_local/$f" "$CONFIG/wezterm/"
    fi
done
rm -rf "$wezterm_local"

# The XDG config is the only WezTerm config; drop the legacy symlink so it
# cannot shadow the palette, and bump the mtime so a running WezTerm reloads.
rm -f "$HOME/.wezterm.lua"
touch "$CONFIG/wezterm/wezterm.lua"

# Shell files live beside the config directories, not inside one.
rm -f "$CONFIG/starship.toml"
cp "$ROOT/themes/realistic/.config/starship.toml" "$CONFIG/starship.toml"
rm -rf "$CONFIG/fastfetch"
cp -a "$ROOT/themes/realistic/.config/fastfetch" "$CONFIG/fastfetch"

say "Installing the cursor theme"
mkdir -p "$ICONS"
cp -a "$ROOT/themes/realistic/assets/cursors/." "$ICONS/"
cp "$ROOT/assets/cursors/LICENSE" "$STORE/LICENSE-cursors"

say "Installing generated art and the hold map"
mkdir -p "$CONFIG/hypr/wallpapers"
rm -f "$CONFIG/hypr/wallpapers/"*.png "$CONFIG/hypr/wallpapers/"*.svg
cp "$ROOT/themes/realistic/assets/wallpapers/"*.png "$CONFIG/hypr/wallpapers/"
rm -f "$CONFIG/hypr/wordwall"*.png "$CONFIG/hypr/lock"*.png
cp "$ROOT/assets/holds.json" "$CONFIG/hypr/holds.json"
cp "$ROOT/assets/holds.json" "$STORE/holds.json"
mkdir -p "$CONFIG/hypr/assets"
cp "$ROOT/themes/realistic/assets/chrome/grand-frame.png" "$CONFIG/hypr/assets/grand-frame.png"

say "Installing shared helpers"
mkdir -p "$STORE/scripts"
cp "$ROOT/scripts/screenshot.sh" "$ROOT/scripts/recover-lock.sh" \
   "$ROOT/scripts/keys.sh" "$ROOT/scripts/clipboard.sh" \
   "$ROOT/scripts/clipboard-store.py" \
   "$ROOT/scripts/hold.py" "$ROOT/scripts/terminal.sh" \
   "$ROOT/scripts/load-plugins.sh" "$ROOT/scripts/caps-lock.sh" \
   "$ROOT/scripts/sddm-theme.sh" "$ROOT/scripts/skyrim-date.py" \
   "$ROOT/scripts/bluetooth-action.py" \
   "$STORE/scripts/"
# Clean out helpers from pre-Quickshell installs.
rm -f "$STORE/scripts/shouts.sh" "$STORE/scripts/windows.sh" \
      "$STORE/scripts/osd.sh" "$STORE/scripts/power.sh" \
      "$STORE/scripts/connect-dialog.sh" "$STORE/scripts/connect_dialog.py" \
      "$STORE/scripts/control_center.py" "$STORE/scripts/control-center.sh" \
      "$STORE/scripts/calendar.py" "$STORE/scripts/rofi-x11.sh" \
      "$STORE/scripts/lock-frames.sh" "$STORE/scripts/media.sh" \
      "$STORE/scripts/wallpicker.py" "$STORE/scripts/wallpicker.sh" \
      "$STORE/scripts/wifi.sh" "$STORE/scripts/bluetooth.sh" \
      "$STORE/scripts/wallpaper.sh"
chmod +x "$STORE/scripts/screenshot.sh" \
         "$STORE/scripts/recover-lock.sh" \
         "$STORE/scripts/keys.sh" \
         "$STORE/scripts/clipboard.sh" \
         "$STORE/scripts/clipboard-store.py" \
         "$STORE/scripts/hold.py" \
         "$STORE/scripts/terminal.sh" \
         "$STORE/scripts/load-plugins.sh" \
         "$STORE/scripts/caps-lock.sh" \
         "$STORE/scripts/sddm-theme.sh" \
         "$STORE/scripts/skyrim-date.py" \
         "$STORE/scripts/bluetooth-action.py"

say "Generating the lock frames"
if [ -f "$ROOT/assets/Skyrim Final Hd Live Wallpaper_1080p.mp4" ] && command -v ffmpeg >/dev/null 2>&1; then
    "$ROOT/scripts/make_lock_frames.sh" \
        "$ROOT/assets/Skyrim Final Hd Live Wallpaper_1080p.mp4" \
        "$STORE/lockframes" || say "Lock frames failed; the lock falls back to its color"
else
    say "Skipping lock frames (video or ffmpeg missing); the lock falls back to its color"
fi

say "Installing fonts (Cinzel, EB Garamond, Oswald, JetBrains Mono)"
if compgen -G "$ROOT/assets/fonts/*.ttf" >/dev/null; then
    cp "$ROOT/assets/fonts/"*.ttf "$FONTS/"
    command -v fc-cache >/dev/null && fc-cache -f "$FONTS" >/dev/null
fi

say "Installing the SDDM login theme"
if command -v sddm >/dev/null 2>&1 && [ -d /usr/share/sddm/themes ]; then
    if "$STORE/scripts/sddm-theme.sh" install &&
       "$STORE/scripts/sddm-theme.sh" select realistic; then
        :
    else
        say "SDDM theme was not installed; run scripts/sddm-theme.sh with sudo later"
    fi
else
    say "SDDM not found; skipping the login theme"
fi

say "Choosing the terminal type and tab bar"
install_font
install_tabbar

say "Checking session binaries"
missing=()
for bin in hyprland hyprpm hyprctl quickshell hyprpaper hypridle wezterm dolphin ffmpeg \
           grim slurp wl-copy wl-paste wtype brightnessctl playerctl wpctl nmcli \
           bluetoothctl notify-send zenity jq python3 pgrep systemd-inhibit; do
    command -v "$bin" >/dev/null 2>&1 || missing+=("$bin")
done
if [ ${#missing[@]} -gt 0 ]; then
    printf '  missing: %s\n' "${missing[*]}"
    cat <<'EOF'
  install with:
    sudo pacman -S --needed hyprland hyprpm quickshell hyprpaper hypridle \
      wezterm dolphin ffmpeg grim slurp wl-clipboard wtype libnotify zenity \
      brightnessctl playerctl wireplumber pipewire upower \
      networkmanager bluez-utils blueman jq python procps-ng \
      papirus-icon-theme
  optional emergency lock fallback: hyprlock
EOF
fi
if ! [ -d /usr/share/icons/Papirus-Dark ] &&
   ! [ -d "$ICONS/Papirus-Dark" ] &&
   ! [ -d "$HOME/.icons/Papirus-Dark" ]; then
    printf '  missing icon theme: Papirus-Dark (pacman -S papirus-icon-theme)\n'
fi

if command -v hyprctl >/dev/null 2>&1 && hyprctl version >/dev/null 2>&1; then
    say "Reloading the live Hyprland session"
    hyprctl reload >/dev/null 2>&1 || true
    if pgrep -x quickshell >/dev/null 2>&1; then
        say "Restarting Quickshell"
        pkill -x quickshell >/dev/null 2>&1 || true
        for _ in $(seq 1 30); do
            pgrep -x quickshell >/dev/null 2>&1 || break
            sleep 0.1
        done
        hyprctl dispatch 'hl.dsp.exec_cmd("quickshell")' >/dev/null 2>&1 ||
            hyprctl dispatch exec quickshell >/dev/null 2>&1 ||
            setsid -f quickshell >/dev/null 2>&1 </dev/null || true
    fi
fi

cat <<EOF

Done. Required packages (Arch):
  hyprland hyprpm quickshell hyprpaper hypridle wezterm dolphin ffmpeg
  grim slurp wl-clipboard wtype libnotify zenity brightnessctl playerctl
  wireplumber pipewire upower networkmanager bluez-utils blueman jq python procps-ng
  qt5ct qt6ct papirus-icon-theme noto-fonts starship fastfetch
  Optional emergency lock fallback: hyprlock (Quickshell owns the lock screen)
  Window-frame plugin: hyprpm update; hyprpm add https://codeberg.org/zacoons/imgborders; hyprpm enable imgborders
  Optional terminal fallback: foot (the launcher tries it after WezTerm)

Quickshell surfaces: compass bar, OSD, notifications, Tamrielic calendar,
control center (volume/mic/brightness, inline Wi-Fi/Bluetooth),
Atlas of Holds, The Book of Fate journal (apps, windows, shouts, keys),
the clipboard archive, and the session lock. SDDM uses the realistic login gate.

IPC examples (run in the session; qs ipc show lists all targets):
  qs ipc call skyrim getState
  qs ipc call skyrim openPanel clipboard
  qs ipc call skyrim clipboardState
  qs ipc call skyrim openJournal keys
  qs ipc call skyrim showOsd volume 50
  qs ipc call skyrim lock

Controls: SUPER+Return terminal · SUPER+R applications ·
SUPER+Tab window switcher · SUPER+Shift+W wallpaper atlas ·
SUPER+Shift+R shouts · SUPER+Shift+K keybindings ·
SUPER+V clipboard history ·
SUPER+L lock · SUPER+Shift+L restart lock · SUPER+Q close ·
SUPER+F fullscreen · SUPER+Shift+F float ·
SUPER+1..8 holds I–VIII · SUPER+Shift+1..8 move window · SUPER+S scratchpad ·
PRINT region screenshot · Shift+Print full screenshot ·
SUPER+Print save screenshot.
Media/brightness keys update the Quickshell OSD.

The eight holds own workspaces I–VIII and their scenes.
Regenerate the realistic theme from generated/ with:
  python3 scripts/import_generated.py

Config lives in ~/.config/hypr/hyprland.lua (Hyprland >= 0.57 Lua API).
GTK/Qt apps that are already running may need a restart after reinstalling;
WezTerm reloads when the palette changes, but restart it if it lags.
The SDDM login screen uses the realistic gate; log out once after installing
to see it. If the login theme was skipped, run:
  ~/.config/skyrim-rice/scripts/sddm-theme.sh install
  ~/.config/skyrim-rice/scripts/sddm-theme.sh select realistic
EOF
