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
# For what has not proven itself in this VM yet: named, but no failure.
note() {
    local what="$1"
    shift
    if "$@" >/dev/null 2>&1; then say "ok $what"; else say "WARN $what"; fi
}
# choice KEY DEFAULT: what the installer was told to pick.
choice() {
    local item
    while IFS= read -r item; do
        case "$item" in "$1="*) printf '%s\n' "${item#*=}"; return 0 ;; esac
    done < <(tr ';' '\n' <<<"${MODERN_VMTEST_CHOICES:-}")
    printf '%s\n' "$2"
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
CONFIG="$SYS/home/$USER_NAME/.config/modern/config.json"
config_is() { [ "$(jq -r "$1" "$CONFIG")" = "$2" ]; }
as_user() { runuser -u "$USER_NAME" -- "$@"; }
# sudo asks PAM, so this is the password from the installer and the right
# to change the system in one. The wrong one shows that it does ask.
password_works() {
    printf 'modern\n' | as_user sudo -k -S -p '' true \
        && ! printf 'not-the-password\n' | as_user sudo -k -S -p '' true
}
locale_ready() { locale -a | grep -qi "^$1\.utf-\?8\$"; }
online() { nm-online -q -t 60 && getent hosts github.com; }
swap_active() { [ -n "$(swapon --noheadings --show)" ]; }
# program ID: what a ticked box in the Programs step leaves behind.
program() {
    local apps="$SYS/home/$USER_NAME/.local/share/applications" app
    case "$1" in
        steam|discord|spotify-launcher) pacman -Q "$1" ;;
        nvidia-proprietary)
            pacman -Q nvidia-open-dkms nvidia-utils && modinfo -k "$(uname -r)" nvidia
            ;;
        whatsapp) [ -s "$apps/whatsapp.desktop" ] ;;
        proton-suite)
            pacman -Q proton-vpn-gtk-app || return 1
            for app in mail calendar drive pass; do
                [ -s "$apps/proton-$app.desktop" ] || return 1
            done
            ;;
        *) return 1 ;;
    esac
}
desktop_layout() {
    as_user env XDG_RUNTIME_DIR="/run/user/$(id -u "$USER_NAME")" hyprctl -i 0 devices -j \
        | jq -e --arg l "$1" 'any(.keyboards[]; .layout == $l)'
}
no_live_rests() {
    [ ! -e "$SYS/etc/calamares" ] && ! id liveuser \
        && [ ! -e "$SYS/etc/systemd/journald.conf.d/volatile-storage.conf" ] \
        && [ ! -e "$SYS/etc/systemd/logind.conf.d/do-not-suspend.conf" ] \
        && [ ! -e "$SYS/etc/ssh/sshd_config.d/10-archiso.conf" ]
}
CLONE="$SYS/home/$USER_NAME/modern_os"
clone_kept() {
    as_user rm -f "$CLONE/scripts/modern"
    as_user mv "$CLONE" "$CLONE.gone"
    [ -s "$CLONE/scripts/modern" ]
}
# As Settings does it: pkexec leaves PKEXEC_UID, never SUDO_UID.
as_pkexec() { env -u SUDO_UID PKEXEC_UID="$(id -u "$USER_NAME")" "$@"; }
clone_opens() {
    as_pkexec "$CLONE/scripts/repo-protect.sh" unlock && as_user touch "$CLONE/scripts/modern" \
        && as_pkexec "$CLONE/scripts/repo-protect.sh" lock && ! as_user touch "$CLONE/scripts/modern"
}
system_updates() { as_pkexec timeout 900 "$CLONE/scripts/update-apply.sh" --no-snapshot; }
journal_kept() { compgen -G "$SYS/var/log/journal/*/system.journal"; }

say "started on $(uname -r), root is $(findmnt -no FSTYPE / 2>/dev/null)"
check "kernel modules match the booted kernel" test -d "$SYS/usr/lib/modules/$(uname -r)"
if [ -n "${MODERN_VMTEST_CRYPT:-}" ]; then
    check "the disk is encrypted" on_crypt
fi
if [ "${MODERN_VMTEST_BIOS:-0}" = 1 ]; then
    check "started without UEFI" test ! -d /sys/firmware/efi
fi
if [ "$(choice fs btrfs)" = btrfs ]; then
    check "root is btrfs, on @" subvolume / @
    check "home is on @home" subvolume /home @home
    check "snapshots are on @snapshots" subvolume /.snapshots @snapshots
else
    check "root is $(choice fs btrfs)" test "$(findmnt -no FSTYPE /)" = "$(choice fs btrfs)"
fi
check "swap is active" swap_active
check "the root partition holds one file system" one_filesystem
check "nothing of the live system is left" no_live_rests
note "the journal is kept on the disk" journal_kept
check "firewall is on" grep -q '^ENABLED=yes' "$SYS/etc/ufw/ufw.conf"

lang="$(choice lang en_US)"
layout=us
[ "$lang" = en_US ] || layout="${lang%%_*}"
check "system language is $lang" grep -q "^LANG=\"\?$lang.UTF-8" "$SYS/etc/locale.conf"
check "that language is installed" locale_ready "$lang"
check "desktop language is ${lang%%_*}" config_is .language.ui "${lang%%_*}"
check "desktop keyboard is $layout" config_is .input.kbLayout "$layout"
check "console keyboard is $layout" grep -q "^KEYMAP=\"\?$layout" "$SYS/etc/vconsole.conf"
check "time zone is Berlin" grep -q 'Europe/Berlin$' <(readlink "$SYS/etc/localtime")
check "computer name is set" test "$(cat "$SYS/etc/hostname")" = "$USER_NAME"
check "the password from the installer works" password_works
check "network is up" online
check "the browser is installed" pacman -Q vivaldi
while IFS= read -r id; do
    [ -z "$id" ] || check "program $id is installed" program "$id"
done < <(choice programs "" | tr '+' '\n')
note "all package dependencies are met" pacman -Dk

if [ "$(choice autologin no)" = yes ]; then
    # Nobody signs in here: the installer was told to do that by itself.
    check "Settings shows automatic login as on" config_is .general.autologin true
else
    check "automatic login is off" config_is '.general.autologin // false' false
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
fi
check "desktop: Hyprland runs" wait_proc "$USER_NAME" 'Hyprland|hyprland'
check "desktop: shell runs" wait_proc "$USER_NAME" 'qs|quickshell'
check "desktop: shell stays up" stays "$USER_NAME" 'qs|quickshell'
check "desktop: shell loaded its configuration" shell_loaded
note "desktop: keyboard is $layout" desktop_layout "$layout"
note "desktop: sound service runs" wait_proc "$USER_NAME" wireplumber
shot desktop
check "the ModernOS folder cannot be deleted" clone_kept
check "an update may change it and protects it again" clone_opens
check "a system update runs through" system_updates
check "nothing of the update is left open" test ! -e "$SYS/var/lib/modern/update-snapshot"

systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | while read -r unit; do
    say "WARN unit failed: $unit"
done
if [ "$FAILED" -eq 0 ]; then say "PASSED"; else say "FAILED"; fi
# The desktop answers the power button itself, so the host cannot use it.
if [ "$OUT" = /dev/ttyS0 ]; then
    sleep 10
    systemctl poweroff
fi
