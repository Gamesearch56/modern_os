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
printf '%s\n' '{"general":{"autostart":["proton-mail.desktop","proton-calendar.desktop","whatsapp.desktop","missing-app","some-tool"]}}' \
    >"$TMP/home/.config/modern/config.json"
for d in proton-mail proton-calendar whatsapp some-tool; do : >"$TMP/home/.local/share/applications/$d.desktop"; done

out="$(cd "$ROOT/stow/hypr/.config/hypr" && HOME="$TMP/home" XDG_RUNTIME_DIR="$TMP/run" XDG_DATA_DIRS="$TMP/none" \
    PATH="$TMP/run:$PATH" "$LUA" "$ROOT/tests/lua/session-autostart-sim.lua" 2>&1)"
FAIL=0
if printf '%s\n' "$out" | grep -q 'after reload, started:[[:space:]]*4$' \
    && printf '%s\n' "$out" | grep -q 'after a late reload:[[:space:]]*4$'; then
    echo "test-session-autostart: ok a reload during login still opens every app, once"
else
    echo "test-session-autostart: FAIL $out" >&2
    FAIL=1
fi
# An app that only hides its window shows it again, on the background
# workspace from the start: moved there later, it would take the focus and
# open that workspace.
if printf '%s\n' "$out" | grep -q 'closed and ended, started:[[:space:]]*1$' \
    && printf '%s\n' "$out" | grep -q 'closed web app, started:[[:space:]]*1$' \
    && printf '%s\n' "$out" | tr -s '[:space:]' ' ' | grep -Fq 'closed to the tray, started: 1 1 ^some-tool$ special:background silent true' \
    && printf '%s\n' "$out" | grep -q 'window is back, rule on:[[:space:]]*false$' \
    && printf '%s\n' "$out" | tr -s '[:space:]' ' ' | grep -Fq 'closed again, started: 1 true' \
    && printf '%s\n' "$out" | grep -q 'no window came, rule on:[[:space:]]*false$'; then
    echo "test-session-autostart: ok a closed app comes back in the background, by a rule that ends with it"
else
    echo "test-session-autostart: FAIL close: $out" >&2
    FAIL=1
fi
# An app of its own opens on the hidden workspace from the start (exec
# rule); a Vivaldi web app does not (its class rule does that).
if printf '%s\n' "$out" | grep -q 'env MODERN_LAUNCH_QUIET=1 .*modern-launch some-tool \[special:background silent\]$' \
    && ! printf '%s\n' "$out" | grep -q 'vivaldi --app=.*\[special'; then
    echo "test-session-autostart: ok other apps open hidden and quiet (no dock bounce), web apps by their class"
else
    echo "test-session-autostart: FAIL exec rules: $out" >&2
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
