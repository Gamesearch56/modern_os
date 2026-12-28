#!/usr/bin/env bash
# Guardrails along boot → login → lock → shutdown that a refactor could
# quietly drop: the greeter never stores password details or resends the
# password, the lock reports compositor confirmation, power actions log
# and surface refusals, and every session start leaves a log header.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAIL=0
err() { printf 'test-session-safety: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-session-safety: ok %s\n' "$*"; }

QML="$ROOT/stow/shell/.config/quickshell/modern"
AUTH="$ROOT/stow/greeter/.config/quickshell/greeter/GreetdAuth.qml"
GREETD="$ROOT/install/system/greetd"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/modern-session-safety-XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

if ! grep -q 'pendingLen' "$AUTH" \
    && grep -Fq 'root._answered' "$AUTH" && grep -Fq 'Greetd.cancelSession()' "$AUTH" \
    && grep -Fq 'if (root.launched)' "$AUTH"; then
    ok "greeter: no password length in the trace, one answer, failed launch gives the form back"
else
    err "GreetdAuth.qml lost its password or launch guards"
fi

if grep -Fq 'function secured(): bool' "$QML/Services/Session.qml" \
    && grep -Fq 'Session.reportSecure(secure)' "$QML/Modules/Session/Module.qml" \
    && grep -Fq 'compositor has not confirmed the lock' "$QML/Services/Session.qml" \
    && grep -Fq 'onPamMessage' "$QML/Services/SessionAuth.qml"; then
    ok "lock: compositor confirmation is tracked, logged and exposed; PAM refusals are logged"
else
    err "Session lock confirmation or PAM logging missing"
fi

if grep -Fq 'greeter.log' "$GREETD/hyprland.lua" \
    && tail -n 30 "$GREETD/hyprland.lua" | grep -Fq 'exec qs -c greeter]]' \
    && grep -Fq '== login screen' "$GREETD/kiosk.sh" \
    && grep -Fq '== desktop session' "$GREETD/desktop-session.sh"; then
    ok "login screen and desktop session leave log headers; the greeter starts without a log too"
else
    err "greeter/session logging or its unlogged fallback is missing"
fi

mkdir -p "$TMP/bin"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'echo "$*" >>"$STUB/journal"' >"$TMP/bin/logger"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'case "$1" in start) exit 0 ;; *) exit 1 ;; esac' >"$TMP/bin/systemctl"
# Stubbed so the logout test cannot stop this desktop's own daemons.
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'echo "hyprctl $*" >>"$STUB/journal"' >"$TMP/bin/hyprctl"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'echo "pkill $*" >>"$STUB/journal"' >"$TMP/bin/pkill"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'echo "awww $*" >>"$STUB/journal"' >"$TMP/bin/awww"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'printf "notify %s\n" "$*" >>"$STUB/journal"' >"$TMP/bin/notify-send"
chmod +x "$TMP/bin/"*
rc=0
STUB="$TMP" LANG=de_DE.UTF-8 PATH="$TMP/bin:$PATH" "$ROOT/scripts/splash-hold.sh" reboot || rc=$?
if [ "$rc" -ne 0 ] && grep -q 'reboot requested' "$TMP/journal" && grep -q 'reboot refused' "$TMP/journal" \
    && grep -q '^notify .*Neustart nicht möglich' "$TMP/journal"; then
    ok "a refused reboot is logged, shown and returns its error"
else
    err "splash-hold reboot refusal: rc=$rc $(cat "$TMP/journal" 2>/dev/null)"
fi
: >"$TMP/journal"
if STUB="$TMP" PATH="$TMP/bin:$PATH" "$ROOT/scripts/splash-hold.sh" logout \
    && grep -q 'logout requested' "$TMP/journal"; then
    ok "logout is logged"
else
    err "splash-hold logout: $(cat "$TMP/journal" 2>/dev/null)"
fi
if awk '/^pkill .*-x hypridle/ { idle = NR } /^awww kill/ { wall = NR } /^hyprctl dispatch/ { exit_at = NR }
        END { exit !(idle && wall && exit_at > idle && exit_at > wall) }' "$TMP/journal"; then
    ok "logout stops hypridle and the wallpaper daemon before Hyprland exits"
else
    err "logout must stop session clients before hl.dsp.exit: $(cat "$TMP/journal")"
fi

mkdir -p "$TMP/lib"
cp "$ROOT/scripts/splash-hold.sh" "$TMP/lib/"
: >"$TMP/journal"
rc=0
STUB="$TMP" PATH="$TMP/bin:$PATH" "$TMP/lib/splash-hold.sh" poweroff >/dev/null 2>"$TMP/copy.err" || rc=$?
if [ "$rc" -ne 0 ] && [ ! -s "$TMP/copy.err" ] && ! grep -q '^notify' "$TMP/journal"; then
    ok "the login screen's copy refuses without the desktop's translations"
else
    err "splash-hold copy: rc=$rc $(cat "$TMP/copy.err" "$TMP/journal")"
fi

FORM="$QML/Modules/Session/SessionUnlockForm.qml"
if grep -Fq 'keyFilter: () => Session.takeWakeKey()' "$FORM" \
    && grep -Fq 'root.keyFilter(event)' "$QML/Widgets/MTextField.qml" \
    && grep -Fq 'function screensOff()' "$QML/Services/Session.qml" \
    && grep -Fq 'ipc call session screensOff' "$ROOT/scripts/hypridle-apply.sh"; then
    ok "the key that wakes the screens does not reach the password"
else
    err "the wake key must not become part of the password"
fi
if ! grep -Fq 'messageIsError && message.length' "$QML/Services/SessionAuth.qml" \
    && grep -Fq 'value: Session.lastDetail' "$FORM" \
    && grep -Fq 'root.auth.failDetail' "$ROOT/stow/greeter/.config/quickshell/greeter/SessionForm.qml"; then
    ok "lock and login screen say that the account is locked for a while"
else
    err "PAM's reason must be shown on the lock and login screen"
fi
if [ "$(grep -Fc 'if (!Session.locked) PowerMenu.' "$QML/Modules/PowerMenu/Module.qml")" = 2 ]; then
    ok "the power button opens no menu behind the lock screen"
else
    err "PowerMenu IPC must do nothing while locked"
fi

# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'printf started >>"$MODERN_STUB_MARK"' >"$TMP/bin/start-hyprland"
chmod +x "$TMP/bin/start-hyprland"
mark="$TMP/started"
home="$TMP/first-home"
if HOME="$home" XDG_STATE_HOME="$home/.local/state" XDG_SESSION_ID=7 \
    MODERN_SEAT_COVER=0 MODERN_START_HYPRLAND="$TMP/bin/start-hyprland" MODERN_STUB_MARK="$mark" \
    "$GREETD/desktop-session.sh" >"$TMP/session.out" 2>"$TMP/session.err" \
    && [ ! -s "$TMP/session.err" ] \
    && [ "$(cat "$mark")" = started ] \
    && grep -Fq '== desktop session' "$home/.local/state/modern/hyprland.log"; then
    ok "the first desktop start creates its log without a missing-file error"
else
    err "first desktop start: $(cat "$TMP/session.err" 2>/dev/null) log=$(cat "$home/.local/state/modern/hyprland.log" 2>/dev/null)"
fi

[ "$FAIL" -eq 0 ] || exit 1
printf 'test-session-safety: ok\n'
