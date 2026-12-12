#!/usr/bin/env bash
# PRINT tool: "full" captures the active monitor only, PNGs use the
# strongest lossless compression, and recordings use the file-friendly
# x264 settings (not wf-recorder's streaming defaults).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail=0
mkdir -p "$tmp/bin" "$tmp/cfg/modern" "$tmp/home"
printf '{"screenshots":{"directory":"%s/shots","videoDirectory":"%s/videos","copyToClipboard":false,"recordAudio":false}}\n' \
    "$tmp" "$tmp" >"$tmp/cfg/modern/config.json"
stub() { printf '#!/bin/sh\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
# shellcheck disable=SC2016
stub grim 'echo "grim $*" >>"$T/calls"; for a; do last="$a"; done; : >"$last"'
# shellcheck disable=SC2016
stub hyprctl 'case "$*" in "monitors -j") echo "[{\"name\":\"DP-1\",\"focused\":false,\"x\":0,\"y\":0},{\"name\":\"DP-2\",\"focused\":true,\"x\":2560,\"y\":0}]";; *) echo "[]";; esac'
# shellcheck disable=SC2016
stub wf-recorder 'echo "wf-recorder $*" >>"$T/calls"; while [ $# -gt 0 ]; do [ "$1" = -f ] && : >"$2"; shift; done'
export PATH="$tmp/bin:$PATH" T="$tmp" XDG_CONFIG_HOME="$tmp/cfg" HOME="$tmp/home"

"$ROOT/scripts/screenshot.sh" full >/dev/null 2>&1 || true
if grep -q '^grim -l 9 -o DP-2 ' "$tmp/calls"; then
    echo "test-capture-args: ok full screenshot: the active monitor only, PNG at level 9"
else
    echo "test-capture-args: FAIL screenshot: $(cat "$tmp/calls" 2>/dev/null)" >&2; fail=1
fi
"$ROOT/scripts/screencast.sh" full >/dev/null 2>&1 || true
if grep -q 'wf-recorder .*-c libx264 -p preset=veryfast -p crf=17 -p tune=film.* -o DP-2' "$tmp/calls"; then
    echo "test-capture-args: ok recording: veryfast crf 17 without zerolatency, on the active monitor"
else
    echo "test-capture-args: FAIL screencast: $(cat "$tmp/calls")" >&2; fail=1
fi
# The toolbar must be off screen before a capture: Hyprland fades a
# closing layer over the medium duration.
Q="$ROOT/stow/shell/.config/quickshell/modern"
if grep -q 'hudGoneMs: Math.max(60, Motion.mediumMs + Motion.shortMs)' "$Q/Services/Screenshot.qml" \
    && grep -q 'fullGone.restart()' "$Q/Services/Screenshot.qml" \
    && grep -q '_goneMs: Math.max(60, Motion.mediumMs + Motion.shortMs)' "$Q/Services/Recording.qml" \
    && grep -q 'root.arming = false;' "$Q/Services/Recording.qml" \
    && grep -q 'onIntroShownChanged' "$Q/Modules/Screenshot/RecordingBar.qml"; then
    echo "test-capture-args: ok the toolbar and the stop card are gone before the first frame"
else
    echo "test-capture-args: FAIL a capture or recording can start with the screenshot tool on screen" >&2; fail=1
fi
exit "$fail"
