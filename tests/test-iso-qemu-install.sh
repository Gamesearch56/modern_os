#!/usr/bin/env bash
# Local: a full unattended install in QEMU, then the first boot of the
# installed disk up to the login screen and the desktop.
# Not run from ci-check.sh (needs an ISO and KVM); iso-release.sh runs it
# before it uploads an image.
# Usage: test-iso-qemu-install.sh [--iso FILE] [--encrypt] [--bios]
#                                 [--choices "lang=de_DE;fs=ext4;programs=steam"]
# --encrypt installs onto an encrypted disk and types its password at the
# boot screen. The installer offers that, so it has to pass as well.
# --choices picks something else than the defaults, and the first boot
# checks that it arrived (live-choices.sh, iso-firstboot.sh).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${MODERN_ISO_OUT:-$ROOT/iso/out}"
QEMU="$ROOT/scripts/iso-qemu.sh"
SERIAL="$OUT/vm-serial.log"
MONITOR="$OUT/vm-monitor.sock"
SHOTS="$OUT/vm-test"
INSTALL_SEC="${MODERN_ISO_INSTALL_TIMEOUT:-5400}"
START_SEC="${MODERN_ISO_START_TIMEOUT:-900}"
BOOT_SEC="${MODERN_ISO_BOOT_TIMEOUT:-2100}"
SETTLE_SEC="${MODERN_ISO_SETTLE:-30}"
UNLOCK_SEC="${MODERN_ISO_UNLOCK:-20}"
iso_args=()
crypt_args=()
vm_args=()
choices=""
bios=0
# Not the login password: a late keystroke must not log anybody in. y, z
# and - lie elsewhere on a German keyboard.
CRYPT_PASS="disk-yz-secret-7"
qpid=""

die() {
    printf 'test-iso-qemu-install: FAIL %s\n' "$*" >&2
    [ ! -f "$SERIAL" ] || cp -f "$SERIAL" "$SHOTS/failed-serial.log" 2>/dev/null || true
    # What the screen showed when it went wrong.
    if [ -n "$qpid" ] && kill -0 "$qpid" >/dev/null 2>&1; then
        monitor "screendump $SHOTS/failed.png -f png" "screendump $SHOTS/failed.ppm"
    fi
    exit 1
}
log() { printf 'test-iso-qemu-install: %s\n' "$*"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --iso) [ -f "${2:-}" ] || die "no image at ${2:-}"; iso_args=(--iso "$2"); shift ;;
        --encrypt) crypt_args=(--encrypt "$CRYPT_PASS") ;;
        --bios) bios=1; vm_args+=(--bios) ;;
        --choices) choices="${2:-}"; vm_args+=(--choices "$choices"); shift ;;
        *) die "unknown argument: $1" ;;
    esac
    shift
done

[ -x "$QEMU" ] || die "missing $QEMU"
command -v qemu-system-x86_64 >/dev/null 2>&1 || die "qemu-system-x86_64 not on PATH"
[ -c /dev/kvm ] || log "WARNING: no /dev/kvm, this will take hours"
mkdir -p "$SHOTS"
# Pictures of an earlier run would look like this one's.
for old in unlock.png login.png desktop.png failed.png failed.ppm failed-serial.log install-serial.log; do
    rm -f "${SHOTS:?}/${old:?}"
done
rm -f "${SHOTS:?}"/boot-*.ppm

# trap EXIT below.
# shellcheck disable=SC2329
cleanup() {
    [ -z "$qpid" ] || kill "$qpid" >/dev/null 2>&1 || true
}
trap cleanup EXIT

# monitor COMMAND...: one connection, a short pause after each command.
monitor() {
    python3 - "$MONITOR" "$@" <<'PY' >/dev/null 2>&1 || true
import socket, sys, time
s = socket.socket(socket.AF_UNIX)
s.settimeout(5)
s.connect(sys.argv[1])
s.recv(4096)
for command in sys.argv[2:]:
    s.sendall((command + "\n").encode())
    time.sleep(0.25)
time.sleep(1)
PY
}

# QEMU names keys by their place on a US keyboard. A German one has other
# letters there, so press what somebody in front of it would.
key_for() {
    case "$choices:$1" in
        *lang=de_*:y) echo z ;;
        *lang=de_*:z) echo y ;;
        *lang=de_*:-) echo slash ;;
        *:-) echo minus ;;
        *) echo "$1" ;;
    esac
}
# Ctrl+U first clears whatever was typed before the prompt was there.
type_password() {
    local i
    local -a keys=("sendkey ctrl-u")
    for ((i = 0; i < ${#CRYPT_PASS}; i++)); do
        keys+=("sendkey $(key_for "${CRYPT_PASS:i:1}")")
    done
    monitor "${keys[@]}" "sendkey ret"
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
        # Nothing tells the host that the prompt is up, so try now and then.
        if [ "$what" = "first boot" ] && [ "${#crypt_args[@]}" -gt 0 ] \
            && [ "$i" -ge "$UNLOCK_SEC" ] && [ $(((i - UNLOCK_SEC) % 25)) -eq 0 ] \
            && ! grep -Fq "modern-vmtest: started" "$SERIAL" 2>/dev/null; then
            monitor "screendump $SHOTS/unlock.png -f png"
            type_password
        fi
        # GRUB shows an error for ten seconds and then only its menu.
        if [ "$what" = "first boot" ] && [ "$bios" -eq 1 ] && [ "$i" -ge 4 ] && [ "$i" -le 60 ] \
            && [ $((i % 4)) -eq 0 ] && ! grep -Fq "modern-vmtest: started" "$SERIAL" 2>/dev/null; then
            monitor "screendump $SHOTS/boot-$(printf %02d "$i").ppm"
        fi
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
        # An installer that waits for a click would sit here until the limit.
        if [ "$what" = install ] && [ "$i" -ge "$START_SEC" ] \
            && ! grep -Fq "modern-ci: unattended" "$SERIAL" 2>/dev/null; then
            die "install: not running by itself after ${i}s"$'\n'"$(tail -n 80 "$SERIAL" 2>/dev/null || true)"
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
# A disk that had Linux before: v0.9.17 passed on an empty one and did not
# start on a used one.
"$QEMU" --headless --used-disk --unattended "${iso_args[@]}" "${crypt_args[@]}" "${vm_args[@]}" &
qpid=$!
wait_serial "$INSTALL_SEC" "late install finished" "calamares-late: ERROR" "install"
# Calamares still unmounts the target after its last script.
sleep "$SETTLE_SEC"
power_off
# The first boot starts a new log. When that fails, the boot loader's lines
# in this one are what explains it.
cp -f "$SERIAL" "$SHOTS/install-serial.log" 2>/dev/null || true

log "2/2 first boot of the installed disk (at most ${BOOT_SEC}s)"
rm -f "${SERIAL:?}"
"$QEMU" --headless --no-iso --first-boot-test "${crypt_args[@]}" "${vm_args[@]}" &
qpid=$!
wait_serial "$BOOT_SEC" "modern-vmtest: PASSED" "modern-vmtest: FAILED" "first boot"
power_off
tr -d '\r' <"$SERIAL" | grep '^modern-vmtest: ' | grep -v ' shot ' || true
log "passed; pictures of the login screen and the desktop are in $SHOTS"
