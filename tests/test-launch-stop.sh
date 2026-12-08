#!/usr/bin/env bash
# launch-stop.sh stops a slow start by the program's own name, a Flatpak
# with flatpak kill, and never kills a shell or wrapper by name.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STOP="$ROOT/scripts/launch-stop.sh"
FAIL=0
err() { printf 'test-launch-stop: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-launch-stop: ok %s\n' "$*"; }

tmp="$(mktemp -d)"
trap 'kill "${pid:-}" 2>/dev/null || true; rm -rf "$tmp"' EXIT
mkdir -p "$tmp/data/applications" "$tmp/bin"
export XDG_DATA_HOME="$tmp/data" XDG_DATA_DIRS="$tmp/none"

entry() {
    printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n[Desktop Action new]\nExec=other\n' "$1" "$2" \
        >"$tmp/data/applications/$1.desktop"
}

entry slowapp "env FOO=1 $tmp/bin/modernslowapp %U"
entry flat "/usr/bin/flatpak run --branch=stable --command=thing org.example.Flat @@u %u @@"
entry viash "sh -c 'exec thing'"
entry wineapp "env WINEPREFIX=/x wine \"C:\\Game\\game.exe\""

[ "$("$STOP" --dry-run slowapp)" = "pkill -TERM -x -u $(id -un) modernslowapp" ] \
    && ok "a program is stopped by its own name, for this user" || err "slowapp: $("$STOP" --dry-run slowapp)"
[ "$("$STOP" --dry-run flat.desktop)" = "flatpak kill org.example.Flat" ] \
    && ok "a Flatpak is stopped with flatpak kill" || err "flat: $("$STOP" --dry-run flat.desktop 2>&1)"
for id in viash wineapp; do
    if "$STOP" --dry-run "$id" >/dev/null 2>&1; then err "$id was not refused"; else
        [ $? -eq 3 ] && ok "$id (shell or wrapper) is refused" || err "$id: wrong exit"
    fi
done
set +e; "$STOP" --dry-run nosuch >/dev/null 2>&1; rc=$?; set -e
[ $rc -eq 2 ] && ok "a missing entry exits 2" || err "nosuch exit $rc"

# A real stop: a sleep copied under the program's name.
cp "$(command -v sleep)" "$tmp/bin/modernslowapp"
"$tmp/bin/modernslowapp" 30 &
pid=$!
sleep 0.2
"$STOP" slowapp
sleep 0.3
if kill -0 "$pid" 2>/dev/null; then err "the slow program still runs"; else ok "the slow program is stopped"; fi

[ "$FAIL" -eq 0 ] || exit 1
printf 'test-launch-stop: ok\n'
