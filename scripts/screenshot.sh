#!/usr/bin/env bash
# Capture a screenshot into config.json's screenshots.directory. Stock
# English ~/Pictures/Screenshots follows XDG PICTURES (e.g. ~/Bilder).
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: screenshot.sh <region|window|full> [geometry] [output]
EOF
}

MODE="${1:-}"
GEOM_ARG="${2:-}"
OUTPUT_ARG="${3:-}"
if [ "$MODE" = "-h" ] || [ "$MODE" = "--help" ] || [ -z "$MODE" ]; then
    usage
    [ -n "$MODE" ] && exit 0
    exit 2
fi

command -v grim >/dev/null 2>&1 || { echo "screenshot: grim not on PATH" >&2; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/paths.sh
source "$SCRIPT_DIR/lib/paths.sh"

MODERN_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/modern"
DEFAULT_JSON="$MODERN_DIR/config.default.json"
LIVE_JSON="$MODERN_DIR/config.json"

merged() {
    if [ -f "$LIVE_JSON" ] && [ -f "$DEFAULT_JSON" ]; then
        jq -s '.[0] * .[1]' "$DEFAULT_JSON" "$LIVE_JSON"
    elif [ -f "$LIVE_JSON" ]; then
        cat "$LIVE_JSON"
    elif [ -f "$DEFAULT_JSON" ]; then
        cat "$DEFAULT_JSON"
    else
        echo '{}'
    fi
}

# How long each step took, for "why is the screenshot slow"
# (~/.local/state/modern/screenshot.log, last 200 lines kept).
T0="$(date +%s%N)"
STEPS=""
step() { STEPS="$STEPS $1=$(( ($(date +%s%N) - T0) / 1000000 ))ms"; }
log_steps() {
    local dir="${XDG_STATE_HOME:-$HOME/.local/state}/modern" log
    log="$dir/screenshot.log"
    mkdir -p "$dir" 2>/dev/null || return 0
    printf '%s %s%s\n' "$(date -Iseconds)" "$MODE" "$STEPS" >>"$log" 2>/dev/null || return 0
    if [ "$(wc -l <"$log" 2>/dev/null || echo 0)" -gt 400 ]; then
        tail -n 200 "$log" >"$log.tmp" 2>/dev/null && mv -f "$log.tmp" "$log" 2>/dev/null || true
    fi
}

# One jq for every setting: each extra jq is a few tens of ms before the
# picture is taken.
IFS=$'\t' read -r DIR_RAW TEMPLATE COPY EDIT CURSOR FORMAT QUALITY < <(merged | jq -r '[
    (.screenshots.directory // "~/Pictures/Screenshots"),
    (.screenshots.filenameTemplate // "screenshot-%Y%m%d-%H%M%S"),
    (if .screenshots.copyToClipboard == false then "false" else "true" end),
    (.screenshots.openEditorAfterCapture // false | tostring),
    (.screenshots.includeCursor // false | tostring),
    (.screenshots.format // "png" | ascii_downcase),
    (.screenshots.quality // 90 | tostring)
] | @tsv')
DIR="$(xdg_resolve_stills "$DIR_RAW")"
step config

case "$FORMAT" in
    jpg|jpeg) FORMAT="jpeg" ;;
    webp) FORMAT="webp" ;;
    *) FORMAT="png" ;;
esac
if ! [[ "$QUALITY" =~ ^[0-9]+$ ]]; then
    QUALITY=90
fi
if [ "$QUALITY" -gt 100 ]; then
    QUALITY=100
fi
if [ "$QUALITY" -lt 1 ]; then
    QUALITY=1
fi

mkdir -p "$DIR"

# Capture PNG first so swappy can edit; convert after if the user
# picked JPEG/WebP. grim on this stack cannot write WebP.
FILE="$DIR/$(date +"$TEMPLATE").png"

# Fast PNG compression first: the strongest one (-l 9) took a second or
# more on a large HDR screen, and the clipboard waited for it. The file
# gets the strong compression afterwards, in the background (shrink_png):
# the same pixels, the smaller file, nothing to wait for.
GRIM=(grim -l 1)
if [ "$CURSOR" = "true" ]; then
    GRIM+=(-c)
fi

geom=""
slurp_themed() {
    local tokens="${XDG_CONFIG_HOME:-$HOME/.config}/modern/tokens.json"
    if [ -f "$tokens" ]; then
        local scrim primary pcont
        scrim="$(jq -r '.color.scrim' "$tokens")"
        primary="$(jq -r '.color.primary' "$tokens")"
        pcont="$(jq -r '.color.primaryContainer' "$tokens")"
        slurp -b "${scrim}88" -c "$primary" -s "${pcont}44" -w 2
    else
        slurp
    fi
}

# shellcheck source=lib/screen-geom.sh
source "$SCRIPT_DIR/lib/screen-geom.sh"

case "$MODE" in
    region)
        if [ -n "$GEOM_ARG" ]; then
            geom="$(region_to_global "$GEOM_ARG" "$OUTPUT_ARG")"
            wait_hud_gone
        else
            command -v slurp >/dev/null 2>&1 || { echo "screenshot: slurp not on PATH" >&2; exit 1; }
            geom="$(slurp_themed)" || exit 1
        fi
        "${GRIM[@]}" -g "$geom" "$FILE"
        ;;
    window)
        geom="$(hyprctl activewindow -j | jq -r '"\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')"
        "${GRIM[@]}" -g "$geom" "$FILE"
        ;;
    full)
        # The active monitor only, not every screen side by side.
        out="${OUTPUT_ARG:-$(focused_output)}"
        if [ -n "$out" ]; then
            "${GRIM[@]}" -o "$out" "$FILE"
        else
            "${GRIM[@]}" "$FILE"
        fi
        ;;
    *)
        echo "screenshot: unknown mode '$MODE'" >&2
        usage >&2
        exit 2
        ;;
esac

step capture

if [ "$EDIT" = "true" ] && command -v swappy >/dev/null 2>&1; then
    swappy -f "$FILE" || true
fi

# PNG is what paste targets accept. Copy before a JPEG/WebP convert
# deletes the png. setsid/nohup: Quickshell's Process sends SIGHUP to
# this group on exit, which would otherwise reap wl-copy's daemon and
# empty the clipboard.
copy_clip() {
    local f="$1"
    [ -f "$f" ] || return 0
    command -v wl-copy >/dev/null 2>&1 || return 0
    if command -v setsid >/dev/null 2>&1; then
        setsid wl-copy --type image/png < "$f" || true
    else
        nohup wl-copy --type image/png < "$f" >/dev/null 2>&1 || true
    fi
}
if [ "$COPY" != "false" ]; then
    copy_clip "$FILE"
fi
step copied

# Strongest lossless compression, after the copy and detached: the file is
# replaced only once the smaller one is complete.
shrink_png() {
    local f="$1" tool=""
    if command -v magick >/dev/null 2>&1; then
        tool=magick
    elif command -v convert >/dev/null 2>&1; then
        tool=convert
    else
        return 0
    fi
    # shellcheck disable=SC2016 # expanded by the inner sh
    setsid nice -n 19 sh -c '
        f="$1"; tool="$2"; tmp="$f.shrink.png"
        if "$tool" "$f" -define png:compression-level=9 -define png:compression-filter=5 "$tmp" 2>/dev/null \
            && [ -s "$tmp" ] && [ "$(stat -c %s "$tmp")" -lt "$(stat -c %s "$f")" ]; then
            mv -f "$tmp" "$f"
        else
            rm -f "$tmp"
        fi' sh "$f" "$tool" </dev/null >/dev/null 2>&1 &
}

SAVED="$FILE"
case "$FORMAT" in
    jpeg)
        SAVED="${FILE%.png}.jpeg"
        ;;
    webp)
        SAVED="${FILE%.png}.webp"
        ;;
esac
if [ "$SAVED" != "$FILE" ]; then
    if command -v magick >/dev/null 2>&1; then
        magick "$FILE" -quality "$QUALITY" "$SAVED"
    elif command -v convert >/dev/null 2>&1; then
        convert "$FILE" -quality "$QUALITY" "$SAVED"
    else
        echo "screenshot: ImageMagick required for $FORMAT" >&2
        exit 1
    fi
    rm -f "$FILE"
    step converted
else
    shrink_png "$FILE"
fi

log_steps
printf '%s\n' "$SAVED"
