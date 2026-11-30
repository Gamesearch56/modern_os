#!/usr/bin/env bash
# The ES8316 speaker amplifier on AMD ACP laptops stays powered after the
# playback node suspends, and its headphone mixer sums the unused line
# inputs. That is a constant static hiss, including while audio plays on
# HDMI, Bluetooth or a headset, and it drowns the laptop speakers.
# Soft volume (52-acp-speaker.conf) keeps the slider off those steps.
# The amplifier is powered down whenever those speakers are not playing,
# including when nothing else is connected. It is opened at the legal
# 0 dB step only while their sink is running, so playback can be heard.
set -euo pipefail

root="${ACP_SPEAKER_ASOUND:-/proc/asound}"
card=""
failed=""
if [ -n "${ACP_SPEAKER_LOG+x}" ]; then
    logf="$ACP_SPEAKER_LOG"
else
    logf="${XDG_STATE_HOME:-$HOME/.local/state}/modern/acp-speaker.log"
fi

log() {
    [ -n "$logf" ] || return 0
    mkdir -p "$(dirname "$logf")" 2>/dev/null || true
    printf '%s %s\n' "$(date -Is)" "$*" >>"$logf" 2>/dev/null || true
}

find_card() {
    local id name
    for id in "$root"/card[0-9]*; do
        [ -d "$id" ] || continue
        name="$(cat "$id/id" "$id"/pcm*/info 2>/dev/null || true)"
        case "$name" in
            *[Ee][Ss]83*)
                card="${id##*/card}"
                return 0
                ;;
        esac
    done
    return 1
}

set_if() {
    local name="$1" value="$2" err
    if err="$(amixer -c "$card" -q sset "$name" "$value" 2>&1)"; then
        return 0
    fi
    failed="${failed}${failed:+,}${name}"
    log "miss ${name}=${value} ${err//$'\n'/ }"
}

# Line inputs share the only headphone mixer. Leave them out either way.
drop_line() {
    set_if "Left Headphone Mixer LLIN Switch" off
    set_if "Right Headphone Mixer RLIN Switch" off
}

apply_idle() {
    failed=""
    # Mute the analog path before the amplifier GPIO is cycled, so the
    # power-down pop is not the full-scale hiss.
    set_if "Headphone Mixer Volume" 0
    set_if "Headphone Playback Volume" 0
    set_if "DAC Playback Volume" 0
    drop_line
    # On, then off: a pin that was never powered still has the probe-time
    # amplifier enable. The off edge is what releases that GPIO.
    set_if "Speaker" on
    set_if "Speaker Switch" on
    set_if "Speaker" off
    set_if "Speaker Switch" off
}

apply_active() {
    failed=""
    set_if "Headphone Playback Volume" 3
    set_if "Headphone Mixer Volume" 11
    set_if "DAC Playback Volume" 192
    set_if "Left Headphone Mixer Left DAC Switch" on
    set_if "Right Headphone Mixer Right DAC Switch" on
    drop_line
    set_if "Speaker Switch" on
    set_if "Speaker" on
}

# Being the selected output is not enough. With nothing paired the
# speakers stay selected while their node is suspended, and that is
# when the amplifier hisses. Open the path only while it is playing.
speakers_wanted() {
    local state
    state="$(pactl list sinks short 2>/dev/null | awk '/es83xx/ { print $NF; exit }' || true)"
    case "$state" in
        RUNNING|IDLE) return 0 ;;
    esac
    return 1
}

last=""
apply_now() {
    local want="idle" state
    state="$(pactl list sinks short 2>/dev/null | awk '/es83xx/ { print $NF; exit }' || true)"
    case "$state" in
        RUNNING|IDLE) want="active" ;;
    esac
    if [ -n "${ACP_SPEAKER_ONCE:-}" ]; then
        want="$ACP_SPEAKER_ONCE"
    fi
    [ "$want" = "$last" ] && return 0
    case "$want" in
        active) apply_active ;;
        *) apply_idle ;;
    esac
    last="$want"
    log "$want card=$card sink=${state:-none} failed=${failed:-none}"
}

i=0
while [ "$i" -lt 16 ]; do
    if find_card; then
        break
    fi
    i=$((i + 1))
    sleep 0.5
done
if ! find_card; then
    log "no es83xx card"
    exit 0
fi
if ! command -v amixer >/dev/null 2>&1; then
    log "amixer missing"
    exit 0
fi
log "card $card id=$(tr -d '\n' <"$root/card${card}/id" 2>/dev/null || true)"

if [ -n "${ACP_SPEAKER_DECIDE:-}" ]; then
    if speakers_wanted; then
        printf 'active\n'
    else
        printf 'idle\n'
    fi
    exit 0
fi

apply_now
if [ -n "${ACP_SPEAKER_ONCE:-}" ] || ! command -v pactl >/dev/null 2>&1; then
    exit 0
fi
while true; do
    while read -r _; do
        apply_now || true
    done < <(pactl subscribe 2>/dev/null || true)
    log "pactl subscribe ended"
    sleep 1
done
