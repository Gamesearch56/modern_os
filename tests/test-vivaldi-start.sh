#!/usr/bin/env bash
# scripts/vivaldi: three web apps started a moment apart (login autostart)
# all open. A fake browser takes a second to answer; only the first start
# may start it, the others hand their window over once it answers.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAIL=0
err() { printf 'test-vivaldi-start: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-vivaldi-start: ok %s\n' "$*"; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/modern-vivaldi-start-XXXXXX")"
cleanup() {
    pkill -f "$TMP/bin/vivaldi-stable" 2>/dev/null || true
    rm -rf "$TMP"
}
trap cleanup EXIT

export HOME="$TMP/home" XDG_RUNTIME_DIR="$TMP/run" FAKE="$TMP"
unset XDG_CONFIG_HOME
mkdir -p "$TMP/bin" "$TMP/run" "$HOME/.config/vivaldi/Default" "$HOME/.config/modern"
: >"$HOME/.config/modern/vivaldi-basic-store"
printf '{}\n' >"$HOME/.config/vivaldi/Default/Preferences"

# The browser runs once $FAKE/running exists (pgrep -x vivaldi-bin).
cat >"$TMP/bin/pgrep" <<'EOF'
#!/bin/sh
case "$*" in *vivaldi-bin*) [ -e "$FAKE/running" ] ;; *) exit 1 ;; esac
EOF
# A start with a browser answering hands over; one without starts the
# browser, which needs a second before it takes requests.
cat >"$TMP/bin/vivaldi-stable" <<'EOF'
#!/bin/sh
url=""
for a in "$@"; do case "$a" in --app=*) url="${a#--app=}" ;; esac; done
if [ -S "$HOME/.config/vivaldi/SingletonSocket" ]; then
    echo "handoff $url" >>"$FAKE/log"
    exit 0
fi
if [ -e "$FAKE/running" ]; then
    echo "lost $url" >>"$FAKE/log"
    exit 21
fi
: >"$FAKE/running"
echo "browser $url" >>"$FAKE/log"
sleep 1
python3 -c 'import socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$HOME/.config/vivaldi/SingletonSocket"
sleep 3
EOF
chmod 755 "$TMP/bin"/*
export PATH="$TMP/bin:$PATH"

for url in mail calendar whatsapp; do
    "$ROOT/scripts/vivaldi" --app="$url" >/dev/null 2>&1 &
    sleep 0.2
done
for _ in $(seq 1 60); do
    [ "$(wc -l <"$TMP/log" 2>/dev/null || echo 0)" -ge 3 ] && break
    sleep 0.1
done

if [ "$(sort "$TMP/log" 2>/dev/null | tr '\n' ' ')" = "browser mail handoff calendar handoff whatsapp " ]; then
    ok "the first start starts the browser, the others wait for it and hand over"
else
    err "starts: $(tr '\n' ' ' <"$TMP/log" 2>/dev/null)"
fi

: >"$TMP/log"
"$ROOT/scripts/vivaldi" --app=later >/dev/null 2>&1
if [ "$(cat "$TMP/log")" = "handoff later" ]; then
    ok "a start while the browser runs hands over at once"
else
    err "later start: $(cat "$TMP/log")"
fi

# shellcheck disable=SC2016 # the literal text in the file
if grep -Fq 'pgrep -u "$(id -u)" -x vivaldi-bin' "$ROOT/scripts/lib/vivaldi-prefs.sh"; then
    ok "the browser is vivaldi-bin, not a script named vivaldi"
else
    err "vivaldi_is_running must look for vivaldi-bin only"
fi

[ "$FAIL" -eq 0 ] || exit 1
echo "test-vivaldi-start: ok"
