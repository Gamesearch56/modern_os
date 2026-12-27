#!/usr/bin/env bash
# Runs as root inside a freshly installed VM, never on a real system:
# iso-qemu.sh --first-boot-test hands it to the guest's systemd as a
# credential, so the installed disk itself is not changed for the test.
# Reports on the serial port. "shot NAME" asks the host for a picture.
set -u

OUT="${MODERN_VMTEST_OUT:-/dev/ttyS0}"
USER_NAME="${MODERN_VMTEST_USER:-modern}"
WAIT="${MODERN_VMTEST_WAIT:-180}"
HOLD="${MODERN_VMTEST_HOLD:-20}"
SYS="${MODERN_VMTEST_ROOT:-}"
FAILED=0

say() { printf 'modern-vmtest: %s\n' "$*" >>"$OUT"; }
check() {
    local what="$1"
    shift
    if "$@" >/dev/null 2>&1; then say "ok $what"; else say "FAIL $what"; FAILED=1; fi
}
shot() { say "shot $1"; sleep "${MODERN_VMTEST_SHOT:-4}"; }

proc() { pgrep -o -u "$1" -x "$2" 2>/dev/null; }
wait_proc() {
    local i=0
    while [ "$i" -lt "$WAIT" ]; do
        proc "$1" "$2" >/dev/null && return 0
        sleep 1
        i=$((i + 1))
    done
    return 1
}
# Started, and the same process is still there after a while: a shell that
# crashes and is started again would otherwise look healthy.
stays() {
    local pid
    pid="$(proc "$1" "$2")" || return 1
    sleep "$HOLD"
    [ "$(proc "$1" "$2")" = "$pid" ]
}
shell_loaded() { grep -q 'Configuration Loaded' "$SYS/home/$USER_NAME/.local/state/modern/quickshell.log"; }
# lsblk -s lists what the root lies on; an encrypted one has a crypt row.
on_crypt() {
    local dev
    dev="$(findmnt -no SOURCE /)"
    lsblk -nrso TYPE "${dev%%[*}" | grep -qx crypt
}
# subvolume PATH NAME: the installer's default gives snapshots their base.
subvolume() { [ "$(findmnt -no FSTYPE,FSROOT "$1" | tr -s ' ')" = "btrfs /$2" ]; }
# What an older system left behind makes blkid name no UUID at all.
one_filesystem() {
    local dev
    dev="$(findmnt -no SOURCE /)"
    [ "$(wipefs --noheadings --output TYPE "${dev%%[*}" | sort -u | wc -l)" -eq 1 ]
}
no_live_rests() { [ ! -e "$SYS/etc/calamares" ] && ! id liveuser; }

say "started on $(uname -r), root is $(findmnt -no FSTYPE / 2>/dev/null)"
check "kernel modules match the booted kernel" test -d "$SYS/usr/lib/modules/$(uname -r)"
if [ -n "${MODERN_VMTEST_CRYPT:-}" ]; then
    check "the disk is encrypted" on_crypt
fi
check "root is btrfs, on @" subvolume / @
check "home is on @home" subvolume /home @home
check "snapshots are on @snapshots" subvolume /.snapshots @snapshots
[ -n "$(swapon --noheadings --show 2>/dev/null)" ] || say "WARN no swap is active"
check "the root partition holds one file system" one_filesystem
check "nothing of the live system is left" no_live_rests
check "firewall is on" grep -q '^ENABLED=yes' "$SYS/etc/ufw/ufw.conf"

check "login screen: compositor runs" wait_proc greeter 'Hyprland|hyprland'
check "login screen: greeter runs" wait_proc greeter 'qs|quickshell'
check "login screen: greeter stays up" stays greeter 'qs|quickshell'
shot login

# Nobody can type the password here, so the supported automatic login
# opens the desktop. greetd only honours it once per boot, hence the
# removed run file.
check "automatic login can be turned on" \
    bash "$SYS/home/$USER_NAME/modern_os/scripts/autologin-apply.sh" enable "$USER_NAME"
rm -f /run/greetd.run
check "session restarts" systemctl restart greetd.service
check "desktop: Hyprland runs" wait_proc "$USER_NAME" 'Hyprland|hyprland'
check "desktop: shell runs" wait_proc "$USER_NAME" 'qs|quickshell'
check "desktop: shell stays up" stays "$USER_NAME" 'qs|quickshell'
check "desktop: shell loaded its configuration" shell_loaded
shot desktop

systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | while read -r unit; do
    say "WARN unit failed: $unit"
done
if [ "$FAILED" -eq 0 ]; then say "PASSED"; else say "FAILED"; fi
# The desktop answers the power button itself, so the host cannot use it.
if [ "$OUT" = /dev/ttyS0 ]; then
    sleep 10
    systemctl poweroff
fi
