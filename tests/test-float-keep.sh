#!/usr/bin/env bash
# "Schwebende Fenster einrasten": a floating window let go past the screen
# edge or under the bar slides back into the free area (modules/float_keep.lua
# against a mock hl); tiles, a hidden window and a switched-off setting stay.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HYPR="$ROOT/stow/hypr/.config/hypr"
LUA="$(command -v lua5.4 || command -v lua || true)"
if [ -z "$LUA" ]; then
    echo "test-float-keep: skip (no lua here)"
    exit 0
fi

if "$LUA" - "$HYPR" <<'LUA'
local hypr = arg[1]
package.path = hypr .. "/?.lua;" .. package.path
local snap = true
package.loaded["modules.config"] = {
    value = function(k, d)
        if k == "windows.snap" then return snap end
        if k == "windows.gapsOut" then return 10 end
        if k == "windows.gapsVertical" then return 8 end
        return d
    end,
}
local moved, binds = {}, {}
hl = {
    bind = function(k, fn, o) binds[#binds + 1] = { k = k, fn = fn, o = o } end,
    timer = function(fn) fn() end,
    get_active_window = function() return nil end,
    dispatch = function(s) moved[#moved + 1] = s end,
    dsp = { window = { move = function(t) return t end } },
}
local keep = dofile(hypr .. "/modules/float_keep.lua")
local mon = { x = 0, y = 0, width = 3840, height = 2160, scale = 2, transform = 0,
    reserved = { top = 40, right = 0, bottom = 60, left = 0 } }
local function win(x, y, w, h, floating)
    return { at = { x = x, y = y }, size = { x = w, y = h }, floating = floating ~= false, monitor = mon, fullscreen = 0 }
end
-- Free area: x 10..1910, y 48..1032 (1920x1080 logical, bar 40, dock 60).
keep.keep(win(1700, -30, 400, 300))
local m = moved[1]
assert(m and m.x == 1510 and m.y == 48, "pulled back from the top right")
moved = {}
keep.keep(win(100, 100, 400, 300))
assert(#moved == 0, "inside stays put")
keep.keep(win(-500, 900, 400, 300, false))
assert(#moved == 0, "a tile is the layout's business")
keep.keep(win(-500, 900, 1, 1))
assert(#moved == 0, "a window hidden on its way to another workspace")
snap = false
keep.keep(win(-500, 900, 400, 300))
assert(#moved == 0, "off when snapping is off")
local rel = binds[1]
assert(rel and rel.k == "mouse:272" and rel.o.release and rel.o.non_consuming, "title-bar drags: release, passes through")
LUA
then
    echo "test-float-keep: ok back inside after a drag, tiles and hidden windows untouched"
else
    echo "test-float-keep: FAIL" >&2
    exit 1
fi
