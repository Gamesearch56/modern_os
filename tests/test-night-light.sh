#!/usr/bin/env bash
# Night light schedule math (Services/nightLight.js): times, windows that
# run past midnight, and the half-hour list Settings offers.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
JS="$ROOT/stow/shell/.config/quickshell/modern/Services/nightLight.js"

# scripts/night-light.sh against stub hyprctl / hyprsunset / setsid.
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/state"
cat >"$tmp/bin/hyprctl" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$CALLS"
if [ -e "$RUNNING" ]; then echo ok; else echo "Couldn't connect to hyprsunset"; fi
STUB
cat >"$tmp/bin/setsid" <<'STUB'
#!/usr/bin/env bash
shift
echo "start $*" >>"$CALLS"
touch "$RUNNING"
STUB
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "pkill $*" >>"$CALLS"; rm -f "$RUNNING"\n' >"$tmp/bin/pkill"
# shellcheck disable=SC2016
printf '#!/bin/sh\n[ -e "$RUNNING" ]\n' >"$tmp/bin/pgrep"
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH" XDG_STATE_HOME="$tmp/state" CALLS="$tmp/calls" RUNNING="$tmp/running"
NL="$ROOT/scripts/night-light.sh"
FAIL=0
nl_ok() { echo "test-night-light: ok $*"; }
nl_err() { echo "test-night-light: FAIL $*" >&2; FAIL=1; }

"$NL" on 4000
if grep -qx 'start hyprsunset -t 4000' "$tmp/calls"; then nl_ok "starts hyprsunset when none answers"; else nl_err "start: $(cat "$tmp/calls")"; fi
: >"$tmp/calls"
"$NL" on 3500
if grep -qx 'hyprsunset temperature 3500' "$tmp/calls" && ! grep -q '^start' "$tmp/calls"; then nl_ok "a running one gets the new warmth"; else nl_err "retune: $(cat "$tmp/calls")"; fi
: >"$tmp/calls"
"$NL" off
if grep -qx 'hyprsunset identity' "$tmp/calls" && [ -e "$tmp/running" ]; then nl_ok "off resets the colours and keeps it running"; else nl_err "off: $(cat "$tmp/calls")"; fi
rm -f "$tmp/running"; : >"$tmp/calls"
"$NL" off
if ! grep -q '^start' "$tmp/calls"; then nl_ok "off with none running starts nothing"; else nl_err "off idle: $(cat "$tmp/calls")"; fi
if ! "$NL" on 99 2>/dev/null; then nl_ok "refuses a silly temperature"; else nl_err "accepted 99 K"; fi
if [ -s "$tmp/state/modern/nightlight.log" ]; then nl_ok "writes the log"; else nl_err "no log"; fi
[ "$FAIL" -eq 0 ] || exit 1

if grep -v '^\.pragma' "$JS" | node -e '
    let src = ""; process.stdin.on("data", d => src += d);
    process.stdin.on("end", () => { eval(src);
        function check(cond, what) { if (!cond) { console.error(what); process.exit(1); } }
        check(minutes("21:30") === 1290, "21:30 is 1290 minutes");
        check(minutes("7:05") === 425, "one-digit hours");
        check(minutes("24:00") === -1 && minutes("12:60") === -1 && minutes("x") === -1, "not times");
        const f = minutes("21:00"), t = minutes("07:00");
        check(inWindow(minutes("22:00"), f, t), "late evening is inside 21-07");
        check(inWindow(minutes("03:00"), f, t), "the small hours are inside 21-07");
        check(!inWindow(minutes("07:00"), f, t), "the end time is outside");
        check(!inWindow(minutes("12:00"), f, t), "noon is outside 21-07");
        check(inWindow(minutes("14:00"), minutes("13:00"), minutes("15:00")), "a window within one day");
        check(!inWindow(minutes("14:00"), f, f), "equal times mean never");
        check(!inWindow(0, -1, t), "a broken time means never");
        const c = choices();
        check(c.length === 48 && c[0].value === "00:00" && c[47].value === "23:30" && c[42].value === "21:00", "half-hour list");
    });
'; then
    echo "test-night-light: ok schedule math"
else
    echo "test-night-light: FAIL schedule math" >&2
    exit 1
fi
