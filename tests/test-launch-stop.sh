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

want="pkill -TERM -x -u $(id -un) modernslowapp"
got="$("$STOP" --dry-run slowapp)"
if [ "$got" = "$want" ]; then ok "a program is stopped by its own name, for this user"; else err "slowapp: $got"; fi
got="$("$STOP" --dry-run flat.desktop 2>&1)"
if [ "$got" = "flatpak kill org.example.Flat" ]; then ok "a Flatpak is stopped with flatpak kill"; else err "flat: $got"; fi
for id in viash wineapp; do
    set +e; "$STOP" --dry-run "$id" >/dev/null 2>&1; rc=$?; set -e
    if [ "$rc" -eq 3 ]; then ok "$id (shell or wrapper) is refused"; else err "$id: exit $rc, want 3"; fi
done
set +e; "$STOP" --dry-run nosuch >/dev/null 2>&1; rc=$?; set -e
if [ "$rc" -eq 2 ]; then ok "a missing entry exits 2"; else err "nosuch exit $rc"; fi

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
