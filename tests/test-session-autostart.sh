#!/usr/bin/env bash
# Login autostart (modules/session_apps.lua) against a fake Hyprland: a
# config reload during login drops pending timers, and every app must
# still open, once. Needs a Lua interpreter (lua, lua5.4, luajit or
# texlua); skipped without one.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LUA=""
for c in lua lua5.4 lua5.3 luajit texlua; do
    if command -v "$c" >/dev/null 2>&1; then LUA="$c"; break; fi
done
if [ -z "$LUA" ]; then
    echo "test-session-autostart: skip (no Lua interpreter)"
    exit 0
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/modern-autostart-XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/home/.config/modern" "$TMP/home/.local/share/applications" "$TMP/home/.local/state/modern" "$TMP/run"
printf '%s\n' '{"general":{"autostart":["proton-mail.desktop","proton-calendar.desktop","whatsapp.desktop","missing-app"]}}' \
    >"$TMP/home/.config/modern/config.json"
for d in proton-mail proton-calendar whatsapp; do : >"$TMP/home/.local/share/applications/$d.desktop"; done

out="$(cd "$ROOT/stow/hypr/.config/hypr" && HOME="$TMP/home" XDG_RUNTIME_DIR="$TMP/run" XDG_DATA_DIRS="$TMP/none" \
    PATH="$TMP/run:$PATH" "$LUA" "$ROOT/tests/lua/session-autostart-sim.lua" 2>&1)"
FAIL=0
if printf '%s\n' "$out" | grep -q 'after reload, started:[[:space:]]*3$' \
    && printf '%s\n' "$out" | grep -q 'after a late reload:[[:space:]]*3$'; then
    echo "test-session-autostart: ok a reload during login still opens every app, once"
else
    echo "test-session-autostart: FAIL $out" >&2
    FAIL=1
fi
if grep -q 'skip missing-app' "$TMP/home/.local/state/modern/autostart.log"; then
    echo "test-session-autostart: ok an app without a launcher entry is skipped and logged"
else
    echo "test-session-autostart: FAIL no skip line: $(cat "$TMP/home/.local/state/modern/autostart.log")" >&2
    FAIL=1
fi
[ "$FAIL" -eq 0 ] || exit 1
echo "test-session-autostart: ok"
