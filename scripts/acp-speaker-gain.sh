#!/usr/bin/env bash
# The ES8316 speaker amplifier on AMD ACP laptops stays powered after the
# playback node suspends, and its headphone mixer sums the unused line
# inputs. That is a constant static hiss, including while audio plays on
# HDMI, Bluetooth or a headset, and it drowns the laptop speakers.
# Soft volume (52-acp-speaker.conf) keeps the slider off those steps.
# This powers the amplifier down unless the laptop speakers are actually
# in use, and only then opens the codec path at the legal 0 dB step.
set -euo pipefail

root="${ACP_SPEAKER_ASOUND:-/proc/asound}"
card=""

find_card() {
    local id name
    for id in "$root"/card[0-9]*; do
        [ -r "$id/id" ] || continue
        name="$(tr -d '\n' <"$id/id")"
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
    local name="$1" value="$2"
    amixer -c "$card" -q sset "$name" "$value" 2>/dev/null || true
}

# Line inputs share the only headphone mixer. Leave them out either way.
drop_line() {
    set_if "Left Headphone Mixer LLIN Switch" off
    set_if "Right Headphone Mixer RLIN Switch" off
}

apply_idle() {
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
    set_if "Headphone Playback Volume" 3
    set_if "Headphone Mixer Volume" 11
    set_if "DAC Playback Volume" 192
    set_if "Left Headphone Mixer Left DAC Switch" on
    set_if "Right Headphone Mixer Right DAC Switch" on
    drop_line
    set_if "Speaker Switch" on
    set_if "Speaker" on
}

speakers_wanted() {
    local sink state
    sink="$(pactl get-default-sink 2>/dev/null || true)"
    case "$sink" in
        *es83xx*) return 0 ;;
    esac
    state="$(pactl list sinks short 2>/dev/null | awk '/es83xx/ { print $NF; exit }')"
    [ "$state" = "RUNNING" ]
}

last=""
apply_now() {
    local want="idle"
    if speakers_wanted; then
        want="active"
    fi
    if [ -n "${ACP_SPEAKER_ONCE:-}" ]; then
        want="$ACP_SPEAKER_ONCE"
    fi
    [ "$want" = "$last" ] && return 0
    case "$want" in
        active) apply_active ;;
        *) apply_idle ;;
    esac
    last="$want"
}

i=0
while [ "$i" -lt 16 ]; do
    if find_card; then
        break
    fi
    i=$((i + 1))
    sleep 0.5
done
find_card || exit 0
command -v amixer >/dev/null 2>&1 || exit 0

apply_now
if [ -n "${ACP_SPEAKER_ONCE:-}" ] || ! command -v pactl >/dev/null 2>&1; then
    exit 0
fi
while read -r _; do
    apply_now || true
done < <(pactl subscribe 2>/dev/null || true)
exit 0
