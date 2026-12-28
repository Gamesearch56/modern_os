#!/usr/bin/env bash
# Test VM only: scripts/iso-qemu.sh --unattended --choices passes what the
# test picks instead of the defaults, as "lang=de_DE;fs=ext4;programs=steam+discord".
# The installer pages then start with these. Without that QEMU entry
# nothing happens, so a real computer never gets here.
set -euo pipefail

CHOICES="${MODERN_CHOICES:-/sys/firmware/qemu_fw_cfg/by_name/opt/org.modernos/choices/raw}"
DIR="${MODERN_CHOICES_DIR:-/etc/calamares}"

[ -r "$CHOICES" ] || exit 0
IFS=';' read -ra items < <(tr -d '\n\0' <"$CHOICES"; printf '\n')
for item in "${items[@]}"; do
    value="${item#*=}"
    case "$item" in
        # live-calamares.sh starts the installer in this language.
        lang=[a-z][a-z]_[A-Z][A-Z]) printf '%s\n' "$value" >"$DIR/unattended-lang" ;;
        fs=btrfs|fs=ext4)
            sed -i "s/^defaultFileSystemType:.*/defaultFileSystemType: \"$value\"/" "$DIR/modules/partition.conf"
            ;;
        autologin=yes) sed -i 's/^doAutologin:.*/doAutologin: true/' "$DIR/modules/users.conf" ;;
        # ModernAppsPage.cpp ticks these.
        programs=*) tr '+' '\n' <<<"$value" >"$DIR/unattended-programs" ;;
        *) printf 'modern-ci: unknown choice %s\n' "$item"; exit 1 ;;
    esac
done
printf 'modern-ci: choices %s\n' "${items[*]}"
