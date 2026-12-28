#!/usr/bin/env bash
# An erase install names its root filesystem "modern_os" (Steam and the
# file manager show that name), and nothing in the installer mounts or
# boots by that label: fstab and the bootloader use UUIDs.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAIL=0
err() { printf 'test-installer-partition: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-installer-partition: ok %s\n' "$*"; }

CONF="$ROOT/iso/airootfs/etc/calamares/modules/partition.conf"

# The one layout entry, as written in partition.conf.
layout="$(sed -n '/^partitionLayout:/,/^[^ ]/p' "$CONF")"
if [ "$(grep -c '^  - ' <<<"$layout")" = 1 ] \
    && grep -q '^  - name: "modern_os"$' <<<"$layout" \
    && grep -q '^    filesystem: "unknown"$' <<<"$layout" \
    && grep -q '^    mountPoint: "/"$' <<<"$layout" \
    && grep -q '^    size: 100%$' <<<"$layout"; then
    ok "the root partition of an erase install is labelled modern_os and takes the chosen file system"
else
    err "partition.conf must have one root layout entry named modern_os at 100% with filesystem \"unknown\" (a missing key leaves / unformatted)"
fi
# btrfs first and preselected (snapshots); ext4 can still be picked.
if grep -q '^defaultFileSystemType: "btrfs"$' "$CONF" \
    && grep -q '^availableFileSystemTypes: \["btrfs", "ext4"\]$' "$CONF"; then
    ok "btrfs is the default, ext4 a choice"
else
    err "partition.conf must default to btrfs and offer btrfs and ext4"
fi

if grep -rIq 'LABEL=modern_os\|by-label/modern_os' "$ROOT/iso" "$ROOT/install"; then
    err "something mounts or boots by the modern_os label; use UUIDs"
else
    ok "nothing depends on the label"
fi

# Both switches flip together: with only one, either the checkbox
# comes without its guards or a moved Calamares line stops the build.
HOOK="$ROOT/iso/releng/calamares-limit-languages.py"
if grep -q '^  minLength: 4$' "$ROOT/iso/airootfs/etc/calamares/modules/users.conf" \
    && grep -q 'constexpr int PASS_MIN_LENGTH = 4;' "$HOOK"; then
    ok "login and disk password need four characters"
else
    err "users.conf minLength and PASS_MIN_LENGTH must both be 4"
fi
names="$(sed -n 's/^  forbidden_names: \[ \(.*\) \]$/\1/p' "$ROOT/iso/airootfs/etc/calamares/modules/users.conf")"
taken=""
for name in games mail video audio seat greeter wheel; do
    case ", $names, " in *", $name, "*) ;; *) taken="$taken $name" ;; esac
done
case ", $names, " in *", modern, "*) taken="$taken modern(used by the VM test)" ;; esac
if [ -z "$taken" ]; then
    ok "names useradd would refuse are refused before the disk is erased"
else
    err "users.conf forbidden_names:$taken"
fi
if grep -q '>= 0x1e00' "$ROOT/iso/releng/calamares-modernapps/ModernAppsPage.cpp" \
    && grep -q 'card == Nvidia::Supported' "$ROOT/iso/releng/calamares-modernapps/ModernAppsPage.cpp"; then
    ok "the NVIDIA driver is ticked only for cards it supports"
else
    err "ModernAppsPage.cpp must not tick the driver for cards before Turing"
fi
conf_on="$(sed -n 's/^enableLuksAutomatedPartitioning: //p' "$CONF")"
hook_on="$(sed -n 's/^ENCRYPT_OFFERED = //p' "$HOOK" | tr '[:upper:]' '[:lower:]')"
if [ -n "$conf_on" ] && [ "$conf_on" = "$hook_on" ] && grep -q '^luksGeneration: luks2$' "$CONF"; then
    ok "disk encryption is $([ "$conf_on" = true ] && echo offered || echo hidden) in config and patches alike"
else
    err "enableLuksAutomatedPartitioning ($conf_on) and ENCRYPT_OFFERED ($hook_on) must agree, with luks2"
fi

SWITCH="$ROOT/iso/airootfs/usr/lib/modern/live-encrypt.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp:?}"' EXIT
mkdir -p "$tmp/cal/modules" "$tmp/efi"
switch() {
    cp "$CONF" "$tmp/cal/modules/partition.conf"
    MODERN_ENCRYPT_SECRET="$1" MODERN_ENCRYPT_EFI="$2" \
        MODERN_ENCRYPT_CONF="$tmp/cal/modules/partition.conf" bash "$SWITCH" >/dev/null
    grep -q '^enableLuksAutomatedPartitioning: true$' "$tmp/cal/modules/partition.conf"
}
printf 'secret' >"$tmp/secret"
ticked() { grep -q '^preCheckEncryption: true$' "$1"; }
if ! ticked "$CONF" && { switch "$tmp/none" "$tmp/efi" || true; } && ! ticked "$tmp/cal/modules/partition.conf" \
    && { switch "$tmp/secret" "$tmp/no-efi" || true; } && ! ticked "$tmp/cal/modules/partition.conf"; then
    ok "nobody but the test VM finds encryption ticked"
else
    err "the installer ticks encryption by itself"
fi
if switch "$tmp/secret" "$tmp/efi" && ticked "$tmp/cal/modules/partition.conf" \
    && [ "$(grep -c '^preCheckEncryption:' "$tmp/cal/modules/partition.conf")" -eq 1 ] \
    && [ "$(cat "$tmp/cal/unattended-encrypt")" = secret ]; then
    ok "the test VM ticks encryption and hands over the password"
else
    err "the encrypted VM test cannot switch encryption on"
fi

if grep -A2 -F 'if [ ! -d /sys/firmware/efi ]' "$ROOT/iso/airootfs/usr/lib/modern/live-setup.sh" \
    | grep -Fq 'enableLuksAutomatedPartitioning: false'; then
    ok "a BIOS computer is never offered encryption"
else
    err "live-setup.sh must switch encryption off without UEFI"
fi

[ "$FAIL" -eq 0 ] || exit 1
printf 'test-installer-partition: ok\n'
