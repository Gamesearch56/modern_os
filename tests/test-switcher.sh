#!/usr/bin/env bash
# Alt+Tab: the order (Services/switcherOrder.js) and the Hyprland binds
# (keybinds.lua: Tab steps, letting go of Alt commits, a plain Alt does
# nothing).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MOD="$ROOT/stow/shell/.config/quickshell/modern"
HYPR="$ROOT/stow/hypr/.config/hypr"
FAIL=0
err() { printf 'test-switcher: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-switcher: ok %s\n' "$*"; }

if grep -v '^\.pragma' "$MOD/Services/switcherOrder.js" | node -e '
    let src = ""; process.stdin.on("data", d => src += d);
    process.stdin.on("end", () => { eval(src);
        function check(cond, what) { if (!cond) { console.error(what); process.exit(1); } }
        let r = [];
        r = touch(r, "aaa"); r = touch(r, "0xBBB"); r = touch(r, "aaa");
        check(r.join() === "0xaaa,0xbbb", "touch keeps newest first: " + r);
        const w = [{ address: "0xccc", history: 0 }, { address: "0xbbb", history: 2 }, { address: "0xaaa", history: 1 }, { address: "0xddd", history: -1 }];
        check(order(w, r).map(x => x.address).join() === "0xaaa,0xbbb,0xccc,0xddd", "seen focus first, then Hyprland history");
        check(order(w, []).map(x => x.address).join() === "0xccc,0xaaa,0xbbb,0xddd", "Hyprland history alone");
        check(startIndex(3, true) === 1 && startIndex(3, false) === 2 && startIndex(1, true) === 0, "first step");
        check(step(2, 3, 1) === 0 && step(0, 3, -1) === 2 && step(0, 0, 1) === 0, "wraps around");
    });
'; then
    ok "order and stepping"
else
    err "order"
fi

LUA="$(command -v lua || command -v lua5.4 || command -v luajit || true)"
if [ -z "$LUA" ]; then
    ok "skipped the keybinds check (no lua here)"
else
    if out="$(cd "$HYPR" && "$LUA" - <<'LUA'
package.path = "./?.lua;" .. package.path
local binds, execs = {}, {}
hl = {
    bind = function(keys, d, opts) binds[#binds + 1] = { keys = keys, d = d, opts = opts or {} } end,
    dispatch = function(x) if type(x) == "string" then execs[#execs + 1] = x end end,
    -- Every other dispatcher only has to exist.
    dsp = setmetatable({ exec_cmd = function(c) return c end }, { __index = function()
        return setmetatable({}, { __call = function() return "x" end, __index = function() return function() return "x" end end })
    end }),
}
package.loaded["modules.config"] = { value = function(path, fallback)
    local t = { ["keybinds.switcher"] = "ALT + TAB", ["keybinds.switcherBack"] = "ALT + SHIFT + TAB" }
    return t[path] or fallback
end }
package.loaded["modules.paths"] = setmetatable({}, { __index = function(_, k) return "/x/" .. k end })
package.loaded["modules.xkb"] = { named = {} }
package.loaded["modules.games"] = setmetatable({}, { __index = function() return function() end end })
dofile("modules/keybinds.lua")
local function find(keys) for _, b in ipairs(binds) do if b.keys == keys then return b end end end
local tab, rel, relShift = find("ALT + TAB"), find("ALT + ALT_L"), find("ALT + SHIFT + ALT_L")
assert(tab and find("ALT + SHIFT + TAB"), "tab binds")
assert(rel and rel.opts.release and rel.opts.transparent and rel.opts.non_consuming and relShift, "release binds")
rel.d()
assert(#execs == 0, "a plain Alt release runs nothing")
tab.d()
rel.d()
rel.d()
assert(#execs == 2 and execs[1]:find("switcher next") and execs[2]:find("switcher commit"), table.concat(execs, " | "))
print("ok")
LUA
)"; then
        ok "binds: Tab steps, Alt release commits once, plain Alt is free"
    else
        err "binds: $out"
    fi
fi

[ "$FAIL" -eq 0 ] || exit 1
