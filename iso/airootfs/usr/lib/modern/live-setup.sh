#!/usr/bin/env bash
# Live ISO only: greetd autologins liveuser into cage + Calamares.
# greetd waits for this, so only what the installer reads as it starts
# belongs here. Locales and the xkb filter run from
# modern-live-i18n.service, Wi-Fi from modern-live-wifi.service.
set -euo pipefail

if ! id liveuser >/dev/null 2>&1; then
    useradd -m -s /bin/bash -c "ModernOS live" liveuser
fi
for g in wheel video audio input render storage optical uucp; do
    if getent group "$g" >/dev/null 2>&1; then
        usermod -aG "$g" liveuser || true
    fi
done
passwd -d liveuser >/dev/null 2>&1 || true

# The install chroot has its own /tmp and /run. Keyboard and Wi-Fi logs
# written here are bind-mounted into that chroot and copied onto the
# installed /var/log, which is what a problem report can still read.
install -d -m 1777 /run/modern /run/modern/installer

# Calamares loadLocales() prefers this file over locale.gen and would
# otherwise offer every glibc locale. Overlay only — unpackfs still
# ships the distro copy from the squashfs. SUPPORTED lists every
# language + country from installer-locales.json so the Location step can
# pick de_AT for Vienna; the live locale.gen keeps only each language's
# default, because generating every regional locale here slowed boot and
# the live session never uses them. The installed system gets its own
# locale.gen with all of them commented in (scripts/installer-locales.py).
install -d -m 0755 /usr/share/i18n
python3 - <<'PY'
import json
from pathlib import Path

paths = (
    Path("/usr/lib/modern/installer-locales.json"),
    Path("/etc/modern/installer-locales.json"),
)
data = None
for p in paths:
    if p.is_file():
        data = json.loads(p.read_text(encoding="utf-8"))
        break
if not data:
    raise SystemExit("live-setup: missing installer-locales.json")
defaults, supported = [], []
for loc in data.get("locales") or []:
    glibc = str(loc.get("glibc") or "").strip()
    if glibc:
        defaults.append(f"{glibc} UTF-8")
    for c in loc.get("countries") or []:
        line = f"{str(c.get('glibc') or '').strip()} UTF-8"
        if c.get("glibc") and line not in supported:
            supported.append(line)
if not defaults:
    raise SystemExit("live-setup: installer-locales.json has no glibc entries")
supported = defaults + [line for line in supported if line not in defaults]
Path("/usr/share/i18n/SUPPORTED").write_text("\n".join(supported) + "\n", encoding="utf-8")
Path("/etc/locale.gen").write_text("\n".join(defaults) + "\n", encoding="utf-8")
PY

# See customize_airootfs.sh. Before greetd, because the splash is the first
# thing after it and the installer the second.
if [ -f /usr/lib/modern/live-fontcache.tar ]; then
    install -d -m 0755 /var/cache/fontconfig
    tar -C /var/cache/fontconfig -xf /usr/lib/modern/live-fontcache.tar || true
fi

install -d -m 0755 /home/liveuser/.config/hypr /root/.config/hypr
ln -sfn /etc/modern/live-hyprland.lua /home/liveuser/.config/hypr/hyprland.lua
ln -sfn /etc/modern/live-hyprland.lua /root/.config/hypr/hyprland.lua
chown -R liveuser:liveuser /home/liveuser/.config

# On BIOS the kernel would lie inside the encrypted root, where GRUB cannot
# read it, so the installer must not offer encryption there.
if [ ! -d /sys/firmware/efi ] && [ -f /etc/calamares/modules/partition.conf ]; then
    sed -i 's/^enableLuksAutomatedPartitioning:.*/enableLuksAutomatedPartitioning: false/' \
        /etc/calamares/modules/partition.conf
fi

# Calamares reads unpackfs.conf when it starts, not when the job runs.
# archiso leaves airootfs.sfs on the stick, or under copytoram after the
# "copy to RAM" boot entry unmounts the stick. A single hardcoded path
# then fails with "source filesystem does not exist".
pin_unpackfs_source() {
    local found="" f back conf fs
    local -a candidates=()
    shopt -s nullglob
    candidates=(
        /run/archiso/bootmnt/*/x86_64/airootfs.sfs
        /run/archiso/bootmnt/*/x86_64/airootfs.erofs
        /run/archiso/copytoram/airootfs.sfs
        /run/archiso/copytoram/airootfs.erofs
    )
    shopt -u nullglob
    for f in "${candidates[@]}"; do
        if [ -f "$f" ]; then
            found=$f
            break
        fi
    done
    if [ -z "$found" ]; then
        found="$(find /run/archiso -type f \( -name 'airootfs.sfs' -o -name 'airootfs.erofs' \) -print -quit 2>/dev/null || true)"
    fi
    if [ -z "$found" ] && command -v losetup >/dev/null 2>&1; then
        while IFS= read -r back; do
            back="${back%% (deleted)}"
            if [ -n "$back" ] && [ -f "$back" ]; then
                found=$back
                break
            fi
        done < <(losetup -lnO BACK-FILE 2>/dev/null || true)
    fi
    if [ -z "$found" ]; then
        printf 'live-setup: airootfs image not found; unpackfs keeps its default path\n' >&2
        return 0
    fi
    fs=squashfs
    case "$found" in
        *.erofs) fs=erofs ;;
    esac
    conf=/etc/calamares/modules/unpackfs.conf
    if [ ! -f "$conf" ]; then
        printf 'live-setup: missing %s\n' "$conf" >&2
        return 0
    fi
    python3 - "$conf" "$found" "$fs" <<'PY'
import sys
path, src, fs = sys.argv[1:]
lines = open(path, encoding="utf-8").read().splitlines(True)
out = []
for line in lines:
    if line.startswith("  - source:"):
        out.append(f'  - source: "{src}"\n')
    elif line.startswith("    sourcefs:"):
        out.append(f'    sourcefs: "{fs}"\n')
    else:
        out.append(line)
open(path, "w", encoding="utf-8").write("".join(out))
PY
    printf 'live-setup: unpackfs will read %s\n' "$found"
}

pin_unpackfs_source

# cage takes the first graphics card it sees. This used to be hidden by the
# Wi-Fi scan above greetd; without that wait the real driver may still be
# loading and cage would start on the firmware framebuffer.
udevadm settle --timeout=15 || true
