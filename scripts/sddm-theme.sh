#!/usr/bin/env bash
# Install or select the Skyrim rice SDDM login theme.
#
#   sddm-theme.sh install          install skyrim-realistic under /usr/share/sddm/themes
#   sddm-theme.sh select           set [Theme] Current to skyrim-realistic
#   sddm-theme.sh status           show what is installed and selected
#
# SDDM reads themes as the sddm user, so they must live in the system theme
# directory and be root-owned. The helper prompts for sudo when it runs in a
# terminal.
set -euo pipefail

if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then
    user_home=$(getent passwd "$SUDO_USER" | cut -d: -f6)
    [ -n "$user_home" ] || { echo "sddm-theme: cannot resolve $SUDO_USER's home directory" >&2; exit 1; }
    CONFIG="$user_home/.config"
else
    CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
fi
STORE="$CONFIG/skyrim-rice"
# The script's parent directory holds themes/ both in the repo checkout and in
# the installed store, so running ./scripts/sddm-theme.sh never installs a
# stale store copy of the QML theme.
THEME_SOURCE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
THEME_DIR=/usr/share/sddm/themes
CONF_DIR=/etc/sddm.conf.d
CONF="$CONF_DIR/skyrim-rice.conf"
THEMES=(realistic)

die() {
    echo "sddm-theme: $*" >&2
    exit 1
}

as_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    else
        command -v sudo >/dev/null 2>&1 || die "sudo is required to install a login theme"
        sudo "$@"
    fi
}

check_sddm() {
    command -v sddm >/dev/null 2>&1 || die "SDDM is not installed"
    [ -d "$THEME_DIR" ] || die "$THEME_DIR does not exist"
}

valid_theme() {
    [ "${1:-}" = realistic ]
}

copy_theme() {
    local theme="$1"
    local src="$THEME_SOURCE/themes/$theme/sddm"
    local dest="$THEME_DIR/skyrim-$theme"
    local frame_src="$STORE/lockframes"
    local frame manifest="" count=0
    local -a frames=()

    [ -f "$src/Main.qml" ] || die "theme source missing: $src"
    echo "sddm-theme: installing skyrim-$theme"
    as_root rm -rf "$dest"
    as_root install -d -m 0755 "$dest"
    as_root cp -a "$src/." "$dest/"

    # The greeter runs as the sddm user and cannot reach the user's home.
    # Copy the 1 fps lock frames into the theme and rewrite its manifest;
    # without ffmpeg frames the theme keeps its static background.
    as_root rm -rf "$dest/frames"
    if [ -d "$frame_src" ]; then
        for frame in "$frame_src"/*.jpg; do
            [ -f "$frame" ] || continue
            frames+=("$frame")
            manifest="${manifest:+$manifest, }\"${frame##*/}\""
        done
    fi
    if [ ${#frames[@]} -gt 0 ]; then
        as_root install -d -m 0755 "$dest/frames"
        as_root cp -f "${frames[@]}" "$dest/frames/"
        printf '.pragma library\nvar frames = [%s]\n' "$manifest" |
            as_root tee "$dest/frames.js" >/dev/null
        count=${#frames[@]}
        echo "sddm-theme: copied $count lock frames into skyrim-$theme"
    else
        printf '.pragma library\nvar frames = []\n' |
            as_root tee "$dest/frames.js" >/dev/null
        echo "sddm-theme: no lock frames in $frame_src; skyrim-realistic uses its static background" >&2
    fi

    as_root chown -R root:root "$dest"
    as_root find "$dest" -type d -exec chmod 0755 {} +
    as_root find "$dest" -type f -exec chmod 0644 {} +
}

write_current() {
    local theme="$1"
    as_root install -d -m 0755 "$CONF_DIR"
    printf '[Theme]\nCurrent=skyrim-%s\n' "$theme" | as_root tee "$CONF" >/dev/null
    echo "sddm-theme: selected skyrim-$theme"
}

cmd=${1:-status}
case "$cmd" in
    install)
        check_sddm
        for theme in "${THEMES[@]}"; do
            copy_theme "$theme"
        done
        as_root rm -rf "$THEME_DIR/skyrim-pixel"
        ;;
    select)
        theme=${2:-realistic}
        valid_theme "$theme" || die "usage: sddm-theme.sh select realistic"
        check_sddm
        copy_theme "$theme"
        write_current "$theme"
        ;;
    status)
        current=""
        if [ -f "$CONF" ]; then
            current=$(sed -n 's/^Current=//p' "$CONF" | tail -n 1)
        fi
        if [ -z "$current" ] && [ -f "$CONF_DIR/kde_settings.conf" ]; then
            current=$(sed -n 's/^Current=//p' "$CONF_DIR/kde_settings.conf" | tail -n 1)
        fi
        echo "selected: ${current:-none}"
        for theme in "${THEMES[@]}"; do
            if [ -f "$THEME_DIR/skyrim-$theme/Main.qml" ]; then
                echo "installed: skyrim-$theme"
            else
                echo "missing:   skyrim-$theme"
            fi
        done
        ;;
    *)
        die "usage: sddm-theme.sh install|select [realistic]|status"
        ;;
esac
