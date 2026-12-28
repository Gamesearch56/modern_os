#!/usr/bin/env bash
# Runs as root in the Arch container of .github/workflows/vm-install.yml:
# build the ISO from this checkout, install it unattended in QEMU and boot
# the result. The tag exists only in this checkout; nothing is published.
# Usage: ci-vm-install.sh vX.Y.Z
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TAG="${1:-}"
OUT="$ROOT/iso/out"
RESULT="$OUT/vm-result"

die() { printf '::error::%s\n' "$*"; exit 1; }
group() { printf '::endgroup::\n::group::%s\n' "$*"; }

[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "need a vX.Y.Z version (got ${TAG:-nothing})"
[ -n "${CI:-}" ] && [ -f /.dockerenv ] || die "only for the CI container; on a computer use iso-release.sh"
[ -c /dev/kvm ] || die "this runner has no /dev/kvm; without it the install takes many hours. Run the job again"

# The runner reads the cache and the pictures afterwards as its own user.
hand_over() { chown -R "${HOST_UID:-0}:${HOST_GID:-0}" "$OUT" 2>/dev/null || true; }
trap hand_over EXIT

group "Packages"
# The container image leaves out most locale data, and the build checks
# every installer language against it.
sed -i '/^NoExtract/d' /etc/pacman.conf
pacman -Syu --noconfirm
pacman -S --noconfirm glibc tzdata
pacman -S --noconfirm --needed archiso base-devel cairo edk2-ovmf git jq libdrm libx11 libxkbcommon \
    matugen pacman-contrib pkgconf python qemu-desktop qt6-tools sudo wayland xkeyboard-config

group "Provisional tag $TAG"
git config --global --add safe.directory '*'
git config --global user.name "ModernOS CI"
git config --global user.email "ci@localhost"
if git -C "$ROOT" rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
    die "$TAG is released already; the release PR needs a new version in its title"
fi
git -C "$ROOT" tag -a "$TAG" -m "ModernOS $TAG (test)"

group "Build the ISO"
mkdir -p "$RESULT"
"$ROOT/scripts/iso-build.sh" --mkarchiso --public --tag "$TAG" --out "$OUT"
iso="$OUT/modernos-$TAG-x86_64.iso"
[ -f "$iso" ] || die "the build left no $(basename "$iso")"
ls -lh "$iso"
# The VM disk needs the room.
rm -rf "${OUT:?}/work" "${OUT:?}/airootfs"
df -h "$OUT"

# vm_test NAME ARGS...: keeps the pictures and the serial log per run.
vm_test() {
    local name="$1" rc=0
    shift
    MODERN_ISO_OUT="$OUT" MODERN_ISO_QEMU_MEM=6G MODERN_ISO_INSTALL_TIMEOUT=5400 \
        "$ROOT/tests/test-iso-qemu-install.sh" --iso "$iso" "$@" || rc=$?
    mkdir -p "$RESULT/$name"
    cp -a "$OUT/vm-test/." "$RESULT/$name/" 2>/dev/null || true
    cp -a "$OUT/vm-serial.log" "$RESULT/$name/" 2>/dev/null || true
    if [ "$rc" -ne 0 ]; then
        group "Serial log of the failed VM ($name)"
        tail -n 1500 "$OUT/vm-serial.log" 2>/dev/null | tr -d '\r\033' || true
        printf '\n'
        if [ -f "$OUT/vm-test/install-serial.log" ]; then
            group "End of the installation's log ($name)"
            tail -n 600 "$OUT/vm-test/install-serial.log" | tr -d '\r\033' || true
            printf '\n'
        fi
        # Pictures of the start, without those that repeat the one before.
        local shot last=""
        for shot in "$OUT"/vm-test/boot-*.ppm; do
            [ -f "$shot" ] || continue
            if [ -z "$last" ] || ! cmp -s "$last" "$shot"; then
                group "Screen while starting ($name, $(basename "$shot" .ppm | tr -dc 0-9) s)"
                python3 "$ROOT/scripts/lib/ppm-to-log.py" "$shot" || true
                printf '\n'
            fi
            last="$shot"
        done
        if [ -f "$OUT/vm-test/failed.ppm" ]; then
            # The artifact has the picture; this copy can be read from the
            # log alone: base64 of zlib, 4 bits of grey per pixel.
            group "Screen of the failed VM ($name)"
            python3 "$ROOT/scripts/lib/ppm-to-log.py" "$OUT/vm-test/failed.ppm" || true
            printf '\n'
        fi
    fi
    rm -f "${RESULT:?}/$name"/*.ppm
    return "$rc"
}

# Each run picks different things, so that together they go through what
# the installer offers. All of them run even after a failure: one job then
# names everything that is broken.
failed=()
# variant NAME WHAT ARGS...
variant() {
    local name="$1" what="$2"
    shift 2
    group "Install and first boot: $what"
    if vm_test "$name" "$@"; then
        printf -- '- %s: installs and boots to the desktop\n' "$what" >>"$RESULT/summary.md"
    else
        printf -- '- **%s: fails.** The log and pictures are in the vm-install artifact, folder %s.\n' \
            "$what" "$name" >>"$RESULT/summary.md"
        failed+=("$name")
    fi
}

variant plain "defaults, English"
variant german "German, encrypted, with programs" --encrypt \
    --choices "lang=de_DE;programs=steam+discord+spotify-launcher+proton-suite+whatsapp"
variant bios "an old computer without UEFI, automatic login" --bios --choices "autologin=yes"
variant ext4 "ext4, NVIDIA driver" --choices "fs=ext4;programs=nvidia-proprietary"

if [ "${#failed[@]}" -gt 0 ]; then
    die "$TAG fails in: ${failed[*]}; do not release it"
fi
printf '::endgroup::\n'
