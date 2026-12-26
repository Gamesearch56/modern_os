#!/usr/bin/env bash
# Local: a full unattended install in QEMU, then the first boot of the
# installed disk up to the login screen and the desktop.
# Not run from ci-check.sh (needs an ISO and KVM); iso-release.sh runs it
# before it uploads an image. Usage: test-iso-qemu-install.sh [--iso FILE]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${MODERN_ISO_OUT:-$ROOT/iso/out}"
QEMU="$ROOT/scripts/iso-qemu.sh"
SERIAL="$OUT/vm-serial.log"
MONITOR="$OUT/vm-monitor.sock"
SHOTS="$OUT/vm-test"
INSTALL_SEC="${MODERN_ISO_INSTALL_TIMEOUT:-5400}"
BOOT_SEC="${MODERN_ISO_BOOT_TIMEOUT:-1200}"
SETTLE_SEC="${MODERN_ISO_SETTLE:-30}"
iso_args=()
qpid=""

die() {
    printf 'test-iso-qemu-install: FAIL %s\n' "$*" >&2
    [ ! -f "$SERIAL" ] || cp -f "$SERIAL" "$SHOTS/failed-serial.log" 2>/dev/null || true
    exit 1
}
log() { printf 'test-iso-qemu-install: %s\n' "$*"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --iso) [ -f "${2:-}" ] || die "no image at ${2:-}"; iso_args=(--iso "$2"); shift ;;
        *) die "unknown argument: $1" ;;
    esac
    shift
done

[ -x "$QEMU" ] || die "missing $QEMU"
command -v qemu-system-x86_64 >/dev/null 2>&1 || die "qemu-system-x86_64 not on PATH"
[ -c /dev/kvm ] || log "WARNING: no /dev/kvm, this will take hours"
mkdir -p "$SHOTS"
# Pictures of an earlier run would look like this one's.
for old in login.png desktop.png failed-serial.log; do
    rm -f "${SHOTS:?}/${old:?}"
done

# trap EXIT below.
# shellcheck disable=SC2329
cleanup() {
    [ -z "$qpid" ] || kill "$qpid" >/dev/null 2>&1 || true
}
trap cleanup EXIT

monitor() {
    python3 - "$MONITOR" "$1" <<'PY' >/dev/null 2>&1 || true
import socket, sys, time
s = socket.socket(socket.AF_UNIX)
s.settimeout(5)
s.connect(sys.argv[1])
s.recv(4096)
s.sendall((sys.argv[2] + "\n").encode())
time.sleep(1)
PY
}

# Shut the guest down as the power button would, so its disk is unmounted.
power_off() {
    local i=0
    monitor system_powerdown
    while kill -0 "$qpid" >/dev/null 2>&1; do
        if [ "$i" -ge 120 ]; then
            log "the guest did not shut down, stopping it"
            kill "$qpid" >/dev/null 2>&1 || true
            break
        fi
        sleep 1
        i=$((i + 1))
    done
    wait "$qpid" >/dev/null 2>&1 || true
    qpid=""
}

# wait_serial SECONDS OK-TEXT FAIL-TEXT WHAT
wait_serial() {
    local limit="$1" good="$2" bad="$3" what="$4" i=0 name taken=" "
    while [ "$i" -lt "$limit" ]; do
        for name in login desktop; do
            grep -Fq "modern-vmtest: shot $name" "$SERIAL" 2>/dev/null || continue
            case "$taken" in *" $name "*) continue ;; esac
            taken="$taken$name "
            monitor "screendump $SHOTS/$name.png -f png"
        done
        if grep -Fq "$good" "$SERIAL" 2>/dev/null; then
            log "$what: done after ${i}s"
            return 0
        fi
        if grep -Fq "$bad" "$SERIAL" 2>/dev/null; then
            die "$what failed after ${i}s"$'\n'"$(tail -n 80 "$SERIAL")"
        fi
        kill -0 "$qpid" >/dev/null 2>&1 \
            || die "$what: qemu exited early"$'\n'"$(tail -n 80 "$SERIAL" 2>/dev/null || true)"
        sleep 1
        i=$((i + 1))
    done
    die "$what: nothing after ${limit}s"$'\n'"$(tail -n 80 "$SERIAL" 2>/dev/null || true)"
}

log "1/2 unattended install (at most ${INSTALL_SEC}s)"
rm -f "${SERIAL:?}"
"$QEMU" --headless --reset-disk --unattended "${iso_args[@]}" &
qpid=$!
wait_serial "$INSTALL_SEC" "late install finished" "calamares-late: ERROR" "install"
# Calamares still unmounts the target after its last script.
sleep "$SETTLE_SEC"
power_off

log "2/2 first boot of the installed disk (at most ${BOOT_SEC}s)"
rm -f "${SERIAL:?}"
"$QEMU" --headless --no-iso --first-boot-test &
qpid=$!
wait_serial "$BOOT_SEC" "modern-vmtest: PASSED" "modern-vmtest: FAILED" "first boot"
power_off
tr -d '\r' <"$SERIAL" | grep '^modern-vmtest: ' | grep -v ' shot ' || true
log "passed; pictures of the login screen and the desktop are in $SHOTS"
