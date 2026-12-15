#!/usr/bin/env bash
# hyprland.lua loads ~/.config/hypr/waystone.lua last, only when it is a
# readable file, and a broken one cannot stop the rest of the config.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LUA="$(command -v lua5.4 || command -v lua || true)"
if [ -z "$LUA" ]; then
    printf 'test-waystone: skipped (no lua)\n'
    exit 0
fi
FAIL=0
err() { printf 'test-waystone: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-waystone: ok %s\n' "$*"; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
CONF="$ROOT/stow/hypr/.config/hypr/hyprland.lua"
sed -n '/^-- waystone:begin$/,/^-- waystone:end$/p' "$CONF" >"$TMP/block.lua"
[ -s "$TMP/block.lua" ] || { err "no waystone block in hyprland.lua"; exit 1; }
# The block is the last thing in hyprland.lua, so it can override modules.
if [ "$(grep -v '^[[:space:]]*$' "$CONF" | tail -n 1)" = "-- waystone:end" ]; then
    ok "waystone.lua loads after every module"
else
    err "the waystone block must be the end of hyprland.lua"
fi
cat >"$TMP/run.lua" <<LUA
WAYSTONE_RAN = false
dofile("$TMP/block.lua")
print(WAYSTONE_RAN and "ran" or "skipped")
print("after")
LUA
run() { HOME="$1" "$LUA" "$TMP/run.lua" 2>"$TMP/stderr"; }

mkdir -p "$TMP/none/.config/hypr"
if [ "$(run "$TMP/none")" = $'skipped\nafter' ] && [ ! -e "$TMP/none/.config/hypr/waystone.lua" ]; then
    ok "no file: nothing runs and nothing is created"
else
    err "without waystone.lua"
fi

mkdir -p "$TMP/has/.config/hypr"
printf 'WAYSTONE_RAN = true\n' >"$TMP/has/.config/hypr/waystone.lua"
if [ "$(run "$TMP/has")" = $'ran\nafter' ]; then ok "the file runs when it is there"; else err "waystone.lua did not run"; fi

mkdir -p "$TMP/bad/.config/hypr"
printf 'WAYSTONE_RAN = true\nerror("boom")\n' >"$TMP/bad/.config/hypr/waystone.lua"
if [ "$(run "$TMP/bad")" = $'ran\nafter' ] && grep -q 'waystone.lua failed: .*boom' "$TMP/stderr"; then
    ok "an error in it is logged and the config goes on"
else
    err "a broken waystone.lua stopped the config: $(cat "$TMP/stderr")"
fi

mkdir -p "$TMP/syntax/.config/hypr"
printf 'this is not lua (\n' >"$TMP/syntax/.config/hypr/waystone.lua"
if [ "$(run "$TMP/syntax")" = $'skipped\nafter' ] && grep -q 'waystone.lua failed' "$TMP/stderr"; then
    ok "a syntax error is logged too"
else
    err "syntax error: $(cat "$TMP/stderr")"
fi

mkdir -p "$TMP/dir/.config/hypr/waystone.lua"
if [ "$(run "$TMP/dir")" = $'skipped\nafter' ]; then ok "a folder of that name is skipped"; else err "folder named waystone.lua"; fi

[ "$FAIL" -eq 0 ] && printf 'test-waystone: ok\n'
exit "$FAIL"
