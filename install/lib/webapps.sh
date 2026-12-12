#!/usr/bin/env bash
# Web apps (Vivaldi --app windows): Proton Mail, Calendar, Drive and Pass,
# and WhatsApp. They are optional: the installer's Proton Suite and
# WhatsApp ticks, or `modern webapps add`, copy their launcher entries
# from install/webapps into ~/.local/share/applications. They used to be
# stowed for everyone; webapps_keep turns those old links into copies so
# an update keeps what a machine already had.
set -euo pipefail

WEBAPPS_DIR="${WEBAPPS_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../webapps" && pwd)}"
# shellcheck disable=SC2034 # used by scripts/webapps.sh and the installer
WEBAPPS_PROTON=(proton-mail proton-calendar proton-drive proton-pass)

webapps_ids() {
    local f
    for f in "$WEBAPPS_DIR"/*.desktop; do
        [ -f "$f" ] && basename "$f" .desktop
    done
}

# webapps_add HOME ID... — copy the entries (an existing one is replaced).
webapps_add() {
    local home="$1" id dest
    shift
    dest="$home/.local/share/applications"
    mkdir -p "$dest"
    for id in "$@"; do
        case "$id" in
            ""|*/*|.*) return 2 ;;
        esac
        [ -f "$WEBAPPS_DIR/$id.desktop" ] || return 2
        rm -f "$dest/$id.desktop"
        install -m 0644 "$WEBAPPS_DIR/$id.desktop" "$dest/$id.desktop"
    done
}

# webapps_keep HOME — a link the old xdg package left (now dangling) is
# replaced by a copy, before stow_retire would sweep it away; a copy that
# is older than install/webapps (a new icon) is brought up to date.
webapps_keep() {
    local home="$1" id link to
    for id in $(webapps_ids); do
        link="$home/.local/share/applications/$id.desktop"
        if [ -L "$link" ]; then
            to="$(readlink "$link")"
            case "$to" in
                */stow/xdg/.local/share/applications/"$id".desktop)
                    webapps_add "$home" "$id"
                    ;;
            esac
        elif [ -f "$link" ] && ! cmp -s "$link" "$WEBAPPS_DIR/$id.desktop"; then
            webapps_add "$home" "$id"
        fi
    done
}
