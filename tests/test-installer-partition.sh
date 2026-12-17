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

[ "$FAIL" -eq 0 ] || exit 1
printf 'test-installer-partition: ok\n'
