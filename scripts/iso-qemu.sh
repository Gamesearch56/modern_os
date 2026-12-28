#!/usr/bin/env bash
# Boot the newest ModernOS release ISO in QEMU. Does not run mkarchiso,
# Calamares, or provision-iso.sh.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/iso-images.sh
source "$ROOT/scripts/lib/iso-images.sh"
OUT="${MODERN_ISO_OUT:-$ROOT/iso/out}"
HEADLESS=0
KEEP_NVRAM=0
RESET_DISK=0
USED_DISK=0
UNATTENDED=0
NO_ISO=0
WIFI_SIM=0
FIRST_BOOT=0
BIOS=0
CHOICES=""
ISO_FILE=""
ENCRYPT=""

die() { printf 'iso-qemu: ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<'EOF'
Usage: iso-qemu.sh [--disk] [--headless] [--keep-nvram] [--reset-disk]
                   [--unattended] [--no-iso] [--wifi-sim] [--iso FILE]
                   [--first-boot-test] [--encrypt PASSWORD] [--used-disk]
                   [--choices LIST] [--bios]

Boots the newest modernos-v*-x86_64.iso already on this computer
(the repo, iso/out, or a release build cache). $MODERN_ISO_OUT is
searched too.
Always attaches iso/out/vm-disk.qcow2 (created at 64G if missing)
so Calamares has a 16 GiB+ target. --disk is accepted and ignored.
Boots OVMF (edk2-ovmf) so the guest is UEFI, unless --bios is given.
Guest serial is iso/out/vm-serial.log. Never writes outside iso/out/.
--headless uses -display none (no GTK window).
The window uses GTK without OpenGL. gtk,gl=on aborts in epoxy when
the host has no DMABUF GL context.

UEFI ignores -boot order=d. The CD gets bootindex 1 so a leftover
install on vm-disk.qcow2 cannot steal boot (empty root= initramfs).
Firmware NVRAM is reset each run unless --keep-nvram (needed to
reboot into a finished install). --reset-disk recreates the qcow2.
--used-disk (implies --reset-disk) leaves an old ext4 where the installer
puts the root partition, like a computer that had Linux before.
--no-iso attaches no CD at all and keeps NVRAM, so the VM boots the
installed system on vm-disk.qcow2 instead of the installer. Use it
after a successful install; a guest reboot otherwise re-runs the
firmware and the CD's bootindex sends you back into Calamares.
--unattended sets QEMU fw_cfg; the live session creates
/etc/calamares/unattended (auto-next, user modern / password modern).
--wifi-sim drops the virtio NIC (so the Network step does not take the
Ethernet branch) and sets fw_cfg so live-wifi.sh runs live-wifi-sim.sh:
mac80211_hwsim radios plus WPA2 APs the installer can list. The guest
has no uplink — use this to try the Wi-Fi page, not to install.
--iso FILE boots exactly that image instead of the newest one.
--encrypt PASSWORD: with --unattended the installer encrypts the disk
with it (hidden from real users, see partition.conf); with
--first-boot-test the guest check expects an encrypted root.
--choices LIST: with --unattended what to pick instead of the defaults,
"lang=de_DE;fs=ext4;programs=steam+discord" (live-choices.sh); with
--first-boot-test what the guest check expects to find.
--bios boots without UEFI, as computers before about 2012 do. The
installed disk needs it too, also with --no-iso.
--first-boot-test (with --no-iso) passes scripts/lib/iso-firstboot.sh to
the installed system as a systemd credential. It checks the login screen
and the desktop and reports on the serial log; the disk keeps no trace of
the script, but automatic login stays on. A headless VM listens on
iso/out/vm-monitor.sock (QEMU monitor: screendump, system_powerdown).
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --disk) ;;
        --headless) HEADLESS=1 ;;
        --keep-nvram) KEEP_NVRAM=1 ;;
        --reset-disk) RESET_DISK=1 ;;
        --used-disk) USED_DISK=1; RESET_DISK=1 ;;
        --unattended) UNATTENDED=1 ;;
        --no-iso) NO_ISO=1; KEEP_NVRAM=1 ;;
        --wifi-sim) WIFI_SIM=1 ;;
        --first-boot-test) FIRST_BOOT=1 ;;
        --encrypt) ENCRYPT="${2:-}"; [ -n "$ENCRYPT" ] || die "--encrypt needs a password"; shift ;;
        --bios) BIOS=1 ;;
        --choices) CHOICES="${2:-}"; [[ "$CHOICES" =~ ^[A-Za-z0-9_=+\;-]+$ ]] || die "--choices needs a list"; shift ;;
        --iso) ISO_FILE="${2:-}"; [ -f "$ISO_FILE" ] || die "no image at $ISO_FILE"; shift ;;
        -h|--help)
            usage
            exit 0
            ;;
        *) die "unknown argument: $1" ;;
    esac
    shift
done

command -v qemu-system-x86_64 >/dev/null 2>&1 || die "install qemu-desktop (or qemu-full)"

ovmf_code=""
ovmf_vars_src=""
for d in /usr/share/edk2/x64 /usr/share/edk2-ovmf/x64 /usr/share/OVMF/x64; do
    if [ -f "$d/OVMF_CODE.4m.fd" ]; then
        ovmf_code="$d/OVMF_CODE.4m.fd"
        ovmf_vars_src="$d/OVMF_VARS.4m.fd"
        break
    fi
    if [ -f "$d/OVMF_CODE.fd" ]; then
        ovmf_code="$d/OVMF_CODE.fd"
        ovmf_vars_src="$d/OVMF_VARS.fd"
        break
    fi
done
[ "$BIOS" -eq 1 ] || { [ -n "$ovmf_code" ] && [ -f "$ovmf_vars_src" ]; } \
    || die "install edk2-ovmf (systemd-boot needs UEFI firmware in QEMU)"

newest=""
if [ -n "$ISO_FILE" ]; then
    newest="$ISO_FILE"
elif [ "$NO_ISO" -eq 0 ]; then
    newest="$(iso_newest_release "$ROOT" "$OUT")" \
        || die "no modernos-v*-x86_64.iso — build one, or set MODERN_ISO_OUT"
fi

mkdir -p "$OUT"
serial="$OUT/vm-serial.log"
: >"$serial"
command -v qemu-img >/dev/null 2>&1 || die "install qemu-img (Arch splits it from qemu-system-x86)"
disk="$OUT/vm-disk.qcow2"
if [ "$RESET_DISK" -eq 1 ] && [ -f "$disk" ]; then
    rm -f "$disk"
    printf 'iso-qemu: reset %s\n' "$disk"
fi
if [ "$USED_DISK" -eq 1 ]; then
    command -v mkfs.ext4 >/dev/null 2>&1 || die "install e2fsprogs"
    # Behind the 2 MiB gap and the 1024 MiB ESP of partition.conf.
    truncate -s 64G "$disk.raw"
    mkfs.ext4 -q -F -L old_linux -E "offset=$((1026 * 1024 * 1024)),lazy_itable_init=1,lazy_journal_init=1" \
        "$disk.raw" 60G
    qemu-img convert -O qcow2 "$disk.raw" "$disk"
    rm -f "$disk.raw"
fi
[ -f "$disk" ] || qemu-img create -f qcow2 "$disk" 64G
ovmf_vars="$OUT/ovmf-vars.fd"
if [ "$BIOS" -eq 0 ] && { [ "$KEEP_NVRAM" -eq 0 ] || [ ! -f "$ovmf_vars" ]; }; then
    cp -- "$ovmf_vars_src" "$ovmf_vars"
fi

args=(
    -machine q35
    -smp "${MODERN_ISO_QEMU_SMP:-4}"
    -m "${MODERN_ISO_QEMU_MEM:-8G}"
    -serial "file:${serial}"
)
if [ "$WIFI_SIM" -eq 0 ]; then
    args+=(
        -netdev "user,id=net0"
        -device "virtio-net,netdev=net0"
    )
fi
if [ "$NO_ISO" -eq 0 ]; then
    args+=(
        -drive "if=none,id=cd0,media=cdrom,readonly=on,file=${newest}"
        -device "virtio-scsi-pci,id=scsi0"
        -device "scsi-cd,drive=cd0,bootindex=1"
    )
fi
args+=(
    -drive "if=none,id=hd0,file=${disk}"
    -device "virtio-blk-pci,drive=hd0,bootindex=2"
)
if [ "$HEADLESS" -eq 1 ]; then
    args+=(-vga virtio -display none -monitor "unix:$OUT/vm-monitor.sock,server=on,wait=off")
else
    # gl=on asks GtkGLArea for a DMABUF context and aborts when the
    # host has none (Wayland session, no EGL). The guest only needs a
    # framebuffer.
    args+=(-device virtio-vga -display "gtk,gl=off")
fi
# calamares-late.sh writes its log to the serial port too: a failed
# install leaves nothing on the disk.
args+=(-fw_cfg "name=opt/org.modernos/serial-log,string=1")
if [ "$UNATTENDED" -eq 1 ]; then
    args+=(-fw_cfg "name=opt/org.modernos/unattended,string=1")
    [ -z "$ENCRYPT" ] || args+=(-fw_cfg "name=opt/org.modernos/encrypt,string=$ENCRYPT")
    [ -z "$CHOICES" ] || args+=(-fw_cfg "name=opt/org.modernos/choices,string=$CHOICES")
fi
if [ "$WIFI_SIM" -eq 1 ]; then
    args+=(-fw_cfg "name=opt/org.modernos/wifi-sim,string=1")
fi
# systemd (256 and later) reads extra units from SMBIOS strings. The unit
# is part of this one boot only. base64 has no comma, which QEMU would
# read as the next option, and no %, which systemd would expand.
if [ "$FIRST_BOOT" -eq 1 ]; then
    script="$(gzip -9nc "$ROOT/scripts/lib/iso-firstboot.sh" | base64 -w0)"
    unit="$(printf '[Service]\nEnvironment=MODERN_VMTEST_CRYPT=%s\nEnvironment="MODERN_VMTEST_CHOICES=%s"\nEnvironment=MODERN_VMTEST_BIOS=%s\nExecStart=/usr/bin/bash -c "echo %s | base64 -d | gzip -d | bash"\n' "${ENCRYPT:+1}" "$CHOICES" "$BIOS" "$script" | base64 -w0)"
    want="$(printf '[Unit]\nWants=modern-vmtest.service\n' | base64 -w0)"
    cred="type=11,value=io.systemd.credential.binary"
    args+=(
        -smbios "$cred:systemd.extra-unit.modern-vmtest.service=$unit"
        -smbios "$cred:systemd.unit-dropin.multi-user.target=$want"
    )
fi
if [ -c /dev/kvm ]; then
    args+=(-enable-kvm -cpu host)
fi
if [ "$BIOS" -eq 0 ]; then
    args+=(
        -drive "if=pflash,format=raw,unit=0,readonly=on,file=${ovmf_code}"
        -drive "if=pflash,format=raw,unit=1,file=${ovmf_vars}"
    )
fi

if [ "$NO_ISO" -eq 1 ]; then
    printf 'iso-qemu: no CD attached — booting %s\n' "$disk"
else
    printf 'iso-qemu: %s\n' "$newest"
fi
printf 'iso-qemu: guest serial -> %s\n' "$serial"
exec qemu-system-x86_64 "${args[@]}"
