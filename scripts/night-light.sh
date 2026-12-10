#!/usr/bin/env bash
# Night light through hyprsunset (Services/NightLight.qml).
#   night-light.sh on TEMP   warmer colours, TEMP in kelvin (1000-20000)
#   night-light.sh off       normal colours
# One hyprsunset runs in the background and is steered with
# `hyprctl hyprsunset ...`; when that fails (none running, or an old one
# that no longer answers) a fresh one is started with the temperature.
# What happens goes to $XDG_STATE_HOME/modern/nightlight.log.
set -euo pipefail

state="${XDG_STATE_HOME:-$HOME/.local/state}/modern"
mkdir -p "$state"
log="$state/nightlight.log"
# Keep the log short.
if [[ -f "$log" ]] && (($(wc -l <"$log") > 400)); then
    tail -n 200 "$log" >"$log.tmp" && mv "$log.tmp" "$log"
fi

note() {
    printf '%s %s\n' "$(date '+%F %T')" "$*" >>"$log"
}

# hyprsunset answers "ok" through hyprctl when it took the command.
tell() {
    local reply
    reply="$(hyprctl hyprsunset "$@" 2>&1 || true)"
    note "hyprctl hyprsunset $* -> ${reply//$'\n'/ }"
    [[ "$reply" == ok* ]]
}

start() {
    pkill -x hyprsunset 2>/dev/null || true
    sleep 0.2
    note "starting hyprsunset -t $1"
    setsid -f hyprsunset -t "$1" >>"$log" 2>&1 </dev/null
}

case "${1:-}" in
    on)
        temp="${2:-4000}"
        if ! [[ "$temp" =~ ^[0-9]+$ ]] || ((temp < 1000 || temp > 20000)); then
            echo "night-light: temperature must be 1000-20000" >&2
            exit 2
        fi
        if ! tell temperature "$temp"; then
            start "$temp"
        fi
        ;;
    off)
        # Leaving hyprsunset running keeps the next switch instant; if it
        # does not answer, ending it gives the normal colours back too.
        if ! tell identity && pgrep -x hyprsunset >/dev/null 2>&1; then
            pkill -x hyprsunset 2>/dev/null || true
            note "ended hyprsunset"
        fi
        ;;
    *)
        echo "usage: night-light.sh on TEMP | off" >&2
        exit 2
        ;;
esac
