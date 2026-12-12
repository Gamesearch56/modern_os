#!/usr/bin/env bash
# Shared by screenshot.sh and screen-read.sh: turn the screenshot HUD's
# selection into grim geometry, and wait for the HUD to leave the screen.

# HUD mouse coords are output-local. grim -g is compositor-global
# (hyprctl monitors x/y). -o and -g cannot be combined.
region_to_global() {
    local geom="$1"
    local output="$2"
    local xy size x y w h pos ox oy
    xy="${geom%% *}"
    size="${geom#* }"
    x="${xy%%,*}"
    y="${xy#*,}"
    w="${size%%x*}"
    h="${size#*x}"
    if [ -z "$output" ]; then
        printf '%s\n' "$geom"
        return
    fi
    pos="$(hyprctl monitors -j | jq -r --arg o "$output" '
        .[] | select(.name == $o or .description == $o) | "\(.x) \(.y)"
    ' | head -n1)"
    if [ -z "$pos" ] || [ "$pos" = "null" ]; then
        printf '%s\n' "$geom"
        return
    fi
    ox="${pos%% *}"
    oy="${pos#* }"
    printf '%s,%s %sx%s\n' "$((x + ox))" "$((y + oy))" "$w" "$h"
}

# The monitor in use (Hyprland's focused one); "full" captures only it.
focused_output() {
    hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused == true) | .name' | head -n1
}

wait_hud_gone() {
    for _ in $(seq 1 24); do
        if ! hyprctl layers -j 2>/dev/null | jq -e '
            [.. | objects | select(.namespace? == "modern-screenshot")] | length > 0
        ' >/dev/null; then
            return 0
        fi
        sleep 0.05
    done
}
