#!/usr/bin/env bash
# Test VM only: scripts/iso-qemu.sh --unattended --encrypt passes a disk
# password. Tick the installer's encryption box and hand it the password. Without that QEMU entry nothing happens, so a
# real computer never gets here. UEFI only: on BIOS the kernel would lie
# inside the encrypted root, where GRUB cannot read it.
set -euo pipefail

SECRET="${MODERN_ENCRYPT_SECRET:-/sys/firmware/qemu_fw_cfg/by_name/opt/org.modernos/encrypt/raw}"
CONF="${MODERN_ENCRYPT_CONF:-/etc/calamares/modules/partition.conf}"
EFI="${MODERN_ENCRYPT_EFI:-/sys/firmware/efi}"

[ -r "$SECRET" ] && [ -d "$EFI" ] && [ -f "$CONF" ] || exit 0
umask 077
tr -d '\n' <"$SECRET" >"$(dirname "$CONF")/../unattended-encrypt"
sed -i -e '/^preCheckEncryption:/d' \
    -e 's/^enableLuksAutomatedPartitioning:.*/enableLuksAutomatedPartitioning: true\npreCheckEncryption: true/' "$CONF"
printf 'modern-ci: encrypt\n'
