#!/usr/bin/env bash
# Add or remove the optional web apps (`modern webapps ...`).
#   webapps.sh list               ids, with "installed" where present
#   webapps.sh add ID|proton-suite...
#   webapps.sh remove ID|proton-suite...
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../install/lib/webapps.sh
source "$HERE/../install/lib/webapps.sh"

expand() {
    local id
    for id in "$@"; do
        if [ "$id" = "proton-suite" ]; then
            printf '%s\n' "${WEBAPPS_PROTON[@]}"
        else
            printf '%s\n' "$id"
        fi
    done
}

apps="$HOME/.local/share/applications"
case "${1:-list}" in
    list)
        for id in $(webapps_ids); do
            if [ -e "$apps/$id.desktop" ]; then printf '%s installed\n' "$id"; else printf '%s\n' "$id"; fi
        done
        ;;
    add)
        shift
        mapfile -t ids < <(expand "$@")
        [ "${#ids[@]}" -gt 0 ] || { echo "usage: webapps.sh add ID..." >&2; exit 2; }
        webapps_add "$HOME" "${ids[@]}" || { echo "webapps: unknown app (see: webapps.sh list)" >&2; exit 2; }
        ;;
    remove)
        shift
        mapfile -t ids < <(expand "$@")
        for id in "${ids[@]}"; do
            case "$id" in ""|*/*|.*) exit 2 ;; esac
            [ -f "$WEBAPPS_DIR/$id.desktop" ] || { echo "webapps: unknown app $id" >&2; exit 2; }
            rm -f "$apps/$id.desktop"
        done
        ;;
    *)
        sed -n '2,5p' "$0" >&2
        exit 2
        ;;
esac
