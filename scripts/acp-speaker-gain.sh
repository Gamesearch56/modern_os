#!/usr/bin/env bash
# The ES8316 on AMD ACP laptops has one headphone amplifier, muxed to
# the internal speaker. Its mixer also sums the line inputs, and the
# gain steps between the legal ones hiss. Park those registers at the
# 0 dB values from the codec profile and drop the unused inputs.
# WirePlumber leaves the slider in software (52-acp-speaker.conf), so
# a later volume change does not walk the amplifier back into the noise.
set -euo pipefail

root="${ACP_SPEAKER_ASOUND:-/proc/asound}"
settle="${ACP_SPEAKER_SETTLE:-3}"

set_if() {
    local card="$1" name="$2" value="$3"
    amixer -c "$card" -q sset "$name" "$value" 2>/dev/null || true
}

apply_card() {
    local card="$1"
    set_if "$card" "Headphone Playback Volume" 3
    set_if "$card" "Headphone Mixer Volume" 11
    set_if "$card" "DAC Playback Volume" 192
    set_if "$card" "Left Headphone Mixer LLIN Switch" off
    set_if "$card" "Right Headphone Mixer RLIN Switch" off
    set_if "$card" "Left Headphone Mixer Left DAC Switch" on
    set_if "$card" "Right Headphone Mixer Right DAC Switch" on
}

apply_all() {
    local id name card applied=0
    for id in "$root"/card[0-9]*; do
        [ -r "$id/id" ] || continue
        name="$(tr -d '\n' <"$id/id")"
        case "$name" in
            *[Ee][Ss]83*) ;;
            *) continue ;;
        esac
        card="${id##*/card}"
        apply_card "$card"
        applied=1
    done
    if [ "$applied" -eq 1 ]; then
        return 0
    fi
    return 1
}

i=0
while [ "$i" -lt 16 ]; do
    if apply_all; then
        sleep "$settle"
        apply_all || true
        exit 0
    fi
    i=$((i + 1))
    sleep 0.5
done
exit 0
