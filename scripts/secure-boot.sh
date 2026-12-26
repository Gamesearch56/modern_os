#!/usr/bin/env bash
# Opt-in Secure Boot with this computer's own keys (sbctl).
#   secure-boot.sh status    what is on, and which boot files are signed
#   secure-boot.sh enable    sign everything, then hand the keys to the
#                            firmware; needs its "setup mode"
# Order matters: keys reach the firmware only after every boot file has
# been verified as signed, so a stop halfway leaves a computer that boots
# as before. Microsoft's certificates are always enrolled too: graphics
# cards and other hardware carry firmware signed with them, and without
# them some computers no longer start.
# After that sbctl's own hooks sign each new kernel and boot loader.
set -euo pipefail

ROOT="${MODERN_SB_ROOT:-}"
SBCTL="${MODERN_SB_SBCTL:-sbctl}"
BOOT="$ROOT/boot"
LOADER="$ROOT/usr/lib/systemd/boot/efi/systemd-bootx64.efi"

die() { printf 'secure-boot: %s\n' "$*" >&2; exit 1; }
log() { printf 'secure-boot: %s\n' "$*"; }

usage() {
    printf 'usage: secure-boot.sh status|enable\n' >&2
    exit 2
}

flag() { "$SBCTL" status --json 2>/dev/null | jq -r --arg k "$1" '.[$k] // false'; }

# Everything the firmware or systemd-boot starts. Not /EFI/Microsoft: a
# Windows loader is signed by Microsoft already.
boot_files() {
    local file
    for file in "$BOOT/EFI/systemd/systemd-bootx64.efi" "$BOOT/EFI/BOOT/BOOTX64.EFI" \
        "$BOOT/vmlinuz-linux-zen" "$BOOT/modern-keep/vmlinuz"; do
        [ ! -f "$file" ] || printf '%s\n' "$file"
    done
    # kernel-install keeps versioned kernels under the machine id.
    find "$BOOT" -mindepth 3 -maxdepth 3 -type f -name linux 2>/dev/null | sort
}

signed() {
    [ "$("$SBCTL" verify --json "$1" 2>/dev/null | jq -r '[.. | objects | select(has("is_signed")) | .is_signed | tostring] | if length > 0 and all(. == "true" or . == "1") then "yes" else "no" end')" = yes ]
}

need_uefi() {
    [ -d "${MODERN_SB_EFIVARS:-/sys/firmware/efi/efivars}" ] || die "this computer was not started in UEFI mode; Secure Boot needs it"
    [ -f "$BOOT/EFI/systemd/systemd-bootx64.efi" ] || die "no systemd-boot on /boot; only the ModernOS boot loader is supported"
}

show_status() {
    local file
    if ! command -v "$SBCTL" >/dev/null 2>&1; then
        log "sbctl is not installed; 'modern secure-boot enable' installs it"
        return 0
    fi
    log "Secure Boot: $([ "$(flag secure_boot)" = true ] && echo on || echo off)"
    log "firmware setup mode: $([ "$(flag setup_mode)" = true ] && echo on || echo off)"
    [ -r "$BOOT/loader" ] || { log "run it with sudo to list the boot files"; return 0; }
    while IFS= read -r file; do
        if signed "$file"; then log "signed      $file"; else log "NOT SIGNED  $file"; fi
    done < <(boot_files)
}

enable() {
    local file missing=0
    [ -n "$ROOT" ] || [ "$(id -u)" -eq 0 ] || die "run it with sudo"
    need_uefi
    command -v "$SBCTL" >/dev/null 2>&1 || pacman -S --needed --noconfirm sbctl || die "could not install sbctl"

    if [ "$(flag secure_boot)" != true ] && [ "$(flag setup_mode)" != true ]; then
        cat >&2 <<'TXT'
secure-boot: the firmware is not in setup mode, so it takes no new keys.
Nothing was changed. To get there:
  1. systemctl reboot --firmware-setup
  2. In the Secure Boot menu choose "Reset to Setup Mode", "Clear keys" or
     "Delete all Secure Boot variables". Leave Secure Boot off for now.
  3. Save, start ModernOS and run this command again.
If the disk of a Windows on this computer uses BitLocker, have its
recovery key at hand: Windows asks for it after a change like this.
TXT
        exit 3
    fi

    [ "$(flag installed)" = true ] || "$SBCTL" create-keys >/dev/null || die "could not create the keys"
    # systemd copies its loader from here on an update and takes a .signed
    # file when there is one.
    if [ -f "$LOADER" ]; then
        "$SBCTL" sign -s -o "$LOADER.signed" "$LOADER" >/dev/null || die "could not sign $LOADER"
    fi
    while IFS= read -r file; do
        "$SBCTL" sign -s "$file" >/dev/null || die "could not sign $file; the firmware was not touched"
    done < <(boot_files)
    while IFS= read -r file; do
        if signed "$file"; then log "signed $file"; else log "NOT SIGNED $file"; missing=1; fi
    done < <(boot_files)
    [ "$missing" -eq 0 ] || die "not every boot file is signed; the firmware was not touched"

    if [ "$(flag secure_boot)" = true ]; then
        log "Secure Boot is already on and every boot file is signed"
        return 0
    fi
    "$SBCTL" enroll-keys --microsoft || die "the firmware refused the keys; the computer starts as before"
    log "done. Restart, turn Secure Boot on in the firmware (systemctl reboot --firmware-setup),"
    log "then check with: modern secure-boot status"
    log "If it does not start, turn Secure Boot off again; nothing else depends on it."
}

case "${1:-status}" in
    status) show_status ;;
    enable) enable ;;
    *) usage ;;
esac
