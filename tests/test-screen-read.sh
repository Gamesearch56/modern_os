#!/usr/bin/env bash
# scripts/screen-read.sh against stub grim / tesseract / zbarimg: what it
# reads is copied and printed, missing tools name their packages, and
# the picture does not stay behind.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SR="$ROOT/scripts/screen-read.sh"
FAIL=0
err() { printf 'test-screen-read: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-screen-read: ok %s\n' "$*"; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/run"
stub() { printf '#!/usr/bin/env bash\n%s\n' "$2" >"$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
# shellcheck disable=SC2016
stub grim 'echo "grim $*" >>"$T/calls"; for a; do last="$a"; done; echo png >"$last"'
# shellcheck disable=SC2016
stub tesseract 'if [ "$1" = --list-langs ]; then printf "List of available languages:\neng\nosd\n"; exit 0; fi; echo "tesseract $*" >>"$T/calls"; printf "Hello  \n\n\nworld\n\n"'
stub zbarimg 'printf "https://example.org\n"'
# shellcheck disable=SC2016
stub wl-copy 'cat >"$T/clip"'
stub setsid '"$@"'
stub hyprctl 'echo "[]"'
# Only the stubs and the plain tools the script needs, so a real
# tesseract or zbarimg on this computer stays out of the way.
mkdir -p "$tmp/sys"
for t in bash jq sed cat grep head tail mktemp dirname env seq sleep ls chmod; do
    ln -s "$(command -v "$t")" "$tmp/sys/$t"
done
# The coreutils binary itself, not any rm wrapper on this PATH.
for d in /usr/bin /bin; do
    if [ -x "$d/rm" ]; then ln -s "$d/rm" "$tmp/sys/rm"; break; fi
done
export PATH="$tmp/bin:$tmp/sys" T="$tmp" XDG_RUNTIME_DIR="$tmp/run" LANG=en_US.UTF-8

out="$("$SR" text full)"
if [ "$out" = '{"found":true,"text":"Hello\n\nworld"}' ] && [ "$(cat "$tmp/clip")" = $'Hello\n\nworld' ] \
    && grep -q 'grim -s 2' "$tmp/calls" && grep -q -- '-l eng' "$tmp/calls"; then
    ok "text: sharp capture, English, blank lines squeezed, copied"
else
    err "text: $out / $(cat "$tmp/calls")"
fi
if [ -z "$(ls -A "$tmp/run")" ]; then ok "the picture is removed"; else err "left: $(ls "$tmp/run")"; fi

out="$("$SR" qr region "10,20 30x40" "")"
if [ "$out" = '{"found":true,"text":"https://example.org"}' ] && grep -q 'grim -g 10,20 30x40' "$tmp/calls"; then
    ok "qr: region, link copied"
else
    err "qr: $out"
fi

stub zbarimg 'exit 4'
out="$("$SR" qr full)"
if [ "$out" = '{"found":false}' ]; then ok "nothing found says so"; else err "empty: $out"; fi

rm "$tmp/bin/tesseract"
rc=0
out="$("$SR" text full)" || rc=$?
if [ "$rc" = 3 ] && [ "$out" = '{"missing":["tesseract","tesseract-data-eng","tesseract-data-deu"]}' ]; then
    ok "missing tesseract names the packages"
else
    err "missing: rc=$rc $out"
fi

[ "$FAIL" -eq 0 ] || exit 1
