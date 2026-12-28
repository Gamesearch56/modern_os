#!/usr/bin/env bash
# Render hypridle.conf from config.json idle timings and restart hypridle
# only when the file changes. Nested JsonObject ints in QML do not always
# notify; disk JSON is the source of truth.
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: hypridle-apply.sh [--no-restart] [--battery]

Reads general.idleTimings from $XDG_CONFIG_HOME/modern/config.json and
writes $XDG_CONFIG_HOME/hypr/hypridle.conf. Restarts hypridle when the
rendered file differs, or starts it if it is not running.
--battery halves every wait (Settings → Energy, power.batteryIdle), at
least one minute each.
EOF
}

RESTART=1
BATTERY=0
for arg in "$@"; do
    case "$arg" in
        -h | --help)
            usage
            exit 0
            ;;
        --no-restart)
            RESTART=0
            ;;
        --battery)
            BATTERY=1
            ;;
        *)
            usage >&2
            exit 2
            ;;
    esac
done

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CFG="${MODERN_CONFIG_JSON:-${XDG_CONFIG_HOME:-$HOME/.config}/modern/config.json}"
CONF="${MODERN_HYPRIDLE_CONF:-${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hypridle.conf}"
BRIGHT="${MODERN_BRIGHTNESS_SH:-$HERE/brightness.sh}"
LOCK_DIR="${MODERN_HYPRIDLE_LOCK_DIR:-${XDG_RUNTIME_DIR:-/tmp}}"

clamp() {
    local v="$1" d="$2"
    if [[ "$v" =~ ^[0-9]+$ ]] && [ "$v" -eq 0 ]; then
        printf '0\n'
        return
    fi
    if [[ "$v" =~ ^[0-9]+$ ]] && [ "$v" -ge 1 ] && [ "$v" -le 86400 ]; then
        printf '%s\n' "$v"
    else
        printf '%s\n' "$d"
    fi
}

read_sec() {
    local key="$1" default="$2" raw=""
    if [ -f "$CFG" ] && command -v jq >/dev/null 2>&1; then
        raw="$(jq -r --arg k "$key" '.general.idleTimings[$k] // empty' "$CFG" 2>/dev/null || true)"
    fi
    clamp "$raw" "$default"
}

# 0 = Never in Settings. hypridle treats timeout 0 as immediate, so skip.
append_listener() {
    local timeout="$1" on_timeout="$2" on_resume="${3:-}"
    [ "$timeout" -gt 0 ] || return 0
    printf '%s\n' "listener {" "    timeout = ${timeout}" "    on-timeout = ${on_timeout}"
    if [ -n "$on_resume" ]; then
        printf '%s\n' "    on-resume = ${on_resume}"
    fi
    printf '%s\n' "}"
}

dim="$(read_sec dimSec 300)"
off="$(read_sec screenOffSec 600)"
lock="$(read_sec lockSec 600)"
suspend="$(read_sec suspendSec 1800)"

# On battery: half of each wait, never under a minute; Never stays Never.
half() {
    local v="$1"
    if [ "$BATTERY" -eq 1 ] && [ "$v" -gt 0 ]; then
        v=$((v / 2))
        [ "$v" -ge 60 ] || v=60
    fi
    printf '%s\n' "$v"
}
dim="$(half "$dim")"
off="$(half "$off")"
lock="$(half "$lock")"
suspend="$(half "$suspend")"

mkdir -p "$(dirname -- "$CONF")" "$LOCK_DIR"
tmp="$(mktemp "${CONF}.XXXXXX")"
trap 'rm -f -- "$tmp"' EXIT
# inhibit_sleep 3 holds suspend until the compositor reports the session
# lock, so the desktop never shows for a frame on wake. The default
# (auto) does that only for hyprlock; the lock IPC returns at once.
{
    printf '%s\n' \
        "general {" \
        "    lock_cmd = qs -c modern ipc call session lock" \
        "    before_sleep_cmd = qs -c modern ipc call session lock" \
        "    after_sleep_cmd = hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })'; qs -c modern ipc call session screensOn" \
        "    ignore_dbus_inhibit = false" \
        "    inhibit_sleep = 3" \
        "}"
    append_listener "$dim" "${BRIGHT} dim" "${BRIGHT} undim"
    append_listener "$off" \
        "hyprctl dispatch 'hl.dsp.dpms({ action = \"off\" })'; qs -c modern ipc call session screensOff" \
        "hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })'"
    append_listener "$lock" "qs -c modern ipc call session lock"
    append_listener "$suspend" "systemctl suspend"
} >"$tmp"

changed=1
if [ -f "$CONF" ] && cmp -s "$tmp" "$CONF"; then
    changed=0
    rm -f -- "$tmp"
    trap - EXIT
else
    mv -f -- "$tmp" "$CONF"
    trap - EXIT
fi

if [ "$RESTART" -eq 0 ]; then
    exit 0
fi

command -v hypridle >/dev/null 2>&1 || exit 0

LOG="${MODERN_HYPRIDLE_LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/modern/hypridle.log}"

# Close fd 8 in the child. Holding the flock fd in a long-lived
# hypridle makes the next apply (reload_ui) wait forever.
start_hypridle() {
    mkdir -p "$(dirname -- "$LOG")"
    if [ "$(wc -c <"$LOG" 2>/dev/null || printf 0)" -gt 262144 ]; then
        mv -f -- "$LOG" "$LOG.1"
    fi
    printf '== hypridle started %s\n' "$(date -Is)" >>"$LOG"
    nohup hypridle >>"$LOG" 2>&1 8>&- &
    disown $! 2>/dev/null || true
}

mkdir -p "$LOCK_DIR"
{
    flock -w 2 8 || exit 0
    if [ "$changed" -eq 0 ]; then
        pgrep -x hypridle >/dev/null 2>&1 && exit 0
        start_hypridle
        exit 0
    fi
    pkill -x hypridle 2>/dev/null || true
    # Two at once: the new one finds org.freedesktop.ScreenSaver taken and
    # then ignores every video and game for the rest of the session.
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        pgrep -x hypridle >/dev/null 2>&1 || break
        sleep 0.1
    done
    start_hypridle
} 8>"$LOCK_DIR/modern-hypridle-apply.lock"
