#!/usr/bin/env bash
# Read what is on screen: text (tesseract) or QR codes (zbarimg).
#   screen-read.sh <text|qr> <region|window|full> [geometry] [output]
# geometry/output come from the screenshot HUD, as for screenshot.sh.
# The result is copied to the clipboard and printed as one JSON line:
#   {"found": true, "text": "..."}   {"found": false}
#   {"missing": ["tesseract", ...]}  (packages to install; exit 3)
# The picture lives in the private runtime folder and is removed after.
set -euo pipefail

KIND="${1:-}"
MODE="${2:-}"
GEOM_ARG="${3:-}"
OUTPUT_ARG="${4:-}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/screen-geom.sh
source "$SCRIPT_DIR/lib/screen-geom.sh"

case "$KIND" in
    text) need=(tesseract) ;;
    qr) need=(zbarimg) ;;
    *) echo "usage: screen-read.sh <text|qr> <region|window|full> [geometry] [output]" >&2; exit 2 ;;
esac

missing=()
for tool in grim "${need[@]}"; do
    command -v "$tool" >/dev/null 2>&1 || missing+=("$tool")
done
# Text needs at least one language besides the built-in "osd".
langs=""
if [ "$KIND" = text ] && [ ${#missing[@]} -eq 0 ]; then
    have="$(tesseract --list-langs 2>/dev/null | tail -n +2 || true)"
    # The user's language first; English always if it is there.
    want=(eng)
    case "${LANG:-}" in de*) want=(deu eng) ;; esac
    for l in "${want[@]}"; do
        if grep -qx "$l" <<<"$have"; then
            langs="${langs:+$langs+}$l"
        fi
    done
    [ -n "$langs" ] || missing+=(tesseract-data-eng)
fi
if [ ${#missing[@]} -gt 0 ]; then
    pkgs=()
    for m in "${missing[@]}"; do
        case "$m" in
            zbarimg) pkgs+=(zbar) ;;
            tesseract) pkgs+=(tesseract tesseract-data-eng tesseract-data-deu) ;;
            *) pkgs+=("$m") ;;
        esac
    done
    jq -cn '{missing: $ARGS.positional}' --args "${pkgs[@]}"
    exit 3
fi

img="$(mktemp -p "${XDG_RUNTIME_DIR:-/tmp}" screen-read.XXXXXX.png)"
trap 'rm -f "$img"' EXIT

# Text reads better from a sharper picture.
GRIM=(grim)
[ "$KIND" = text ] && GRIM+=(-s 2)
case "$MODE" in
    region)
        geom="$(region_to_global "$GEOM_ARG" "$OUTPUT_ARG")"
        wait_hud_gone
        "${GRIM[@]}" -g "$geom" "$img"
        ;;
    window)
        wait_hud_gone
        geom="$(hyprctl activewindow -j | jq -r '"\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')"
        "${GRIM[@]}" -g "$geom" "$img"
        ;;
    full)
        wait_hud_gone
        out="${OUTPUT_ARG:-$(focused_output)}"
        if [ -n "$out" ]; then
            "${GRIM[@]}" -o "$out" "$img"
        else
            "${GRIM[@]}" "$img"
        fi
        ;;
    *)
        echo "screen-read: unknown mode '$MODE'" >&2
        exit 2
        ;;
esac

if [ "$KIND" = text ]; then
    out="$(tesseract "$img" stdout -l "$langs" 2>/dev/null || true)"
    # Drop the blank lines tesseract leaves between blocks.
    out="$(printf '%s\n' "$out" | sed -e 's/[[:space:]]*$//' | cat -s | sed -e '/./,$!d')"
else
    out="$(zbarimg -q --raw "$img" 2>/dev/null || true)"
fi
out="${out%$'\n'}"

if [ -z "${out//[[:space:]]/}" ]; then
    echo '{"found":false}'
    exit 0
fi
# setsid: Quickshell ends this process group, which would take wl-copy along.
if command -v wl-copy >/dev/null 2>&1; then
    printf '%s' "$out" | setsid wl-copy || true
fi
jq -cn --arg t "$out" '{found: true, text: $t}'
