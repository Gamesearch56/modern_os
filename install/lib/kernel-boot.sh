#!/usr/bin/env bash
# Keep the boot menu on the kernel whose modules are installed.
#
# The linux-zen package deletes the previous /usr/lib/modules tree as
# soon as it installs the new one. mkinitcpio rebuilds the initramfs
# only when the preset's ALL_kver names a file the package copies the
# new vmlinuz onto (/boot/vmlinuz-linux-zen). A preset without that
# line skips the image, systemd-boot keeps the previous kernel, and
# the machine comes back with no Wi-Fi, touchpad, sound, or zram.
#
# Sourced by install.sh and update-apply.sh. Pacman hooks execute it.
# shellcheck disable=SC2034
set -euo pipefail

kernel_boot_note() {
    if [ -z "${KERNEL_BOOT_HOOK:-}" ] && command -v log_info >/dev/null 2>&1; then
        log_info "kernel-boot: $*"
        return 0
    fi
    printf 'kernel-boot: %s\n' "$*"
}

kernel_boot_fail() {
    if [ -z "${KERNEL_BOOT_HOOK:-}" ] && command -v log_error >/dev/null 2>&1; then
        log_error "kernel-boot: $*"
    else
        printf 'kernel-boot: %s\n' "$*" >&2
    fi
    return 1
}

kernel_boot_self() {
    readlink -f "${BASH_SOURCE[0]}"
}

kernel_boot_root() {
    printf '%s' "${KERNEL_BOOT_ROOT:-}"
}

# Empty when this process is not sitting on the live system (a test
# root) and no KERNEL_BOOT_RUNNING was injected.
kernel_boot_running() {
    if [ -n "${KERNEL_BOOT_RUNNING+x}" ]; then
        [ -n "$KERNEL_BOOT_RUNNING" ] || return 1
        printf '%s\n' "$KERNEL_BOOT_RUNNING"
        return 0
    fi
    [ -z "$(kernel_boot_root)" ] || return 1
    uname -r
}

# Stable for one boot. A test root does not read the host's id.
kernel_boot_boot_id() {
    if [ -n "${KERNEL_BOOT_BOOT_ID+x}" ]; then
        printf '%s\n' "$KERNEL_BOOT_BOOT_ID"
        return 0
    fi
    [ -z "$(kernel_boot_root)" ] || return 0
    [ -r /proc/sys/kernel/random/boot_id ] || return 0
    tr -d '[:space:]' </proc/sys/kernel/random/boot_id
    printf '\n'
}

# Newest installed linux-zen, or nothing.
kernel_boot_kver() {
    local root="$1" d name best=""
    [ -d "$root/usr/lib/modules" ] || return 1
    shopt -s nullglob
    for d in "$root"/usr/lib/modules/*/; do
        [ -f "${d}vmlinuz" ] || continue
        [ -f "${d}pkgbase" ] || continue
        [ "$(tr -d '[:space:]' <"${d}pkgbase")" = linux-zen ] || continue
        name="$(basename "$d")"
        if [ -z "$best" ] || [ "$(printf '%s\n%s\n' "$best" "$name" | sort -V | tail -n 1)" = "$name" ]; then
            best="$name"
        fi
    done
    shopt -u nullglob
    [ -n "$best" ] || return 1
    printf '%s\n' "$best"
}

kernel_boot_write_preset() {
    local dest="$1"
    install -d -m 0755 "$(dirname "$dest")"
    cat >"$dest" <<'EOF'
# ALL_kver is where each kernel upgrade copies the new vmlinuz.
# Without it mkinitcpio skips the image and the previous kernel boots
# after its modules have been removed.
ALL_config="/etc/mkinitcpio.conf"
ALL_kver="/boot/vmlinuz-linux-zen"
PRESETS=('default' 'fallback')
default_image="/boot/initramfs-linux-zen.img"
fallback_image="/boot/initramfs-linux-zen-fallback.img"
fallback_options="-S autodetect"
EOF
    chmod 0644 "$dest"
}

# The stock mkinitcpio preset already has this path. A live-image strip
# can replace that file and drop the line; repair either shape.
kernel_boot_preset_pin() {
    local root dest
    root="$(kernel_boot_root)"
    dest="$root/etc/mkinitcpio.d/linux-zen.preset"
    if [ ! -f "$dest" ]; then
        kernel_boot_kver "$root" >/dev/null 2>&1 || return 0
        kernel_boot_write_preset "$dest"
        kernel_boot_note "wrote the linux-zen preset"
        return 0
    fi
    if grep -q '^ALL_kver="/boot/vmlinuz-linux-zen"[[:space:]]*$' "$dest"; then
        return 0
    fi
    if grep -q '^ALL_kver=' "$dest"; then
        grep -v '^ALL_kver=' "$dest" >"$dest.new"
        printf 'ALL_kver="/boot/vmlinuz-linux-zen"\n' >>"$dest.new"
        mv "$dest.new" "$dest"
    else
        printf '\nALL_kver="/boot/vmlinuz-linux-zen"\n' >>"$dest"
    fi
    kernel_boot_note "pinned ALL_kver in the linux-zen preset"
}

kernel_boot_install_hooks() {
    local root self hookdir
    root="$(kernel_boot_root)"
    self="$(kernel_boot_self)"
    install -d -m 0755 "$root/usr/lib/modern" "$root/etc/pacman.d/hooks"
    install -m 0755 "$self" "$root/usr/lib/modern/kernel-boot.sh"
    hookdir="$root/etc/pacman.d/hooks"
    cat >"$hookdir/89-modern-kernel-preset.hook" <<'EOF'
[Trigger]
Type = Path
Operation = Install
Operation = Upgrade
Target = usr/lib/modules/*/vmlinuz

[Action]
Description = Pinning the kernel image path before the initramfs is built...
When = PostTransaction
Exec = /usr/lib/modern/kernel-boot.sh preset
NeedsTargets
EOF
    cat >"$hookdir/95-modern-kernel-boot.hook" <<'EOF'
[Trigger]
Type = Path
Operation = Install
Operation = Upgrade
Target = usr/lib/modules/*/vmlinuz

[Action]
Description = Booting the kernel whose modules were just installed...
When = PostTransaction
Exec = /usr/lib/modern/kernel-boot.sh boot
NeedsTargets
EOF
    chmod 0644 "$hookdir/89-modern-kernel-preset.hook" "$hookdir/95-modern-kernel-boot.hook"
    install -d -m 0755 "$root/etc/systemd/system"
    cat >"$root/etc/systemd/system/modern-boot-confirm.service" <<'EOF'
[Unit]
Description=Keep the boot menu on the kernel that just reached userspace
ConditionPathExists=/boot/loader/entries/modern.conf
After=multi-user.target

[Service]
Type=oneshot
ExecStart=/usr/lib/modern/kernel-boot.sh confirm

[Install]
WantedBy=multi-user.target
EOF
    chmod 0644 "$root/etc/systemd/system/modern-boot-confirm.service"
    if [ -z "$root" ] && command -v systemctl >/dev/null 2>&1; then
        systemctl daemon-reload >/dev/null 2>&1 || true
        systemctl enable modern-boot-confirm.service >/dev/null 2>&1 || true
    fi
}

kernel_boot_prepare() {
    kernel_boot_preset_pin
    kernel_boot_install_hooks
    kernel_boot_shelter
}

kernel_boot_esp_ready() {
    local root
    root="$(kernel_boot_root)"
    if [ -n "$root" ]; then
        [ -d "$root/boot/loader" ] || [ -d "$root/boot/grub" ]
        return
    fi
    if [ -d /boot/loader ] || [ -d /boot/grub ]; then
        return 0
    fi
    findmnt -n -o TARGET /boot 2>/dev/null | grep -qx /boot
}

kernel_boot_field() {
    local key="$1" file="$2" line
    line="$(grep -m1 "^${key}[[:space:]]" "$file" 2>/dev/null || true)"
    printf '%s\n' "${line#"${key}"}" | sed 's/^[[:space:]]*//'
}

# The version field is what systemd-boot appends to the title. After
# that field is removed, the kernel version still sits in the linux path.
kernel_boot_entry_version() {
    local conf="$1" ver linux rel
    ver="$(kernel_boot_field version "$conf")"
    if [ -z "$ver" ]; then
        linux="$(kernel_boot_field linux "$conf")"
        rel="${linux%/*}"
        ver="${rel##*/}"
    fi
    printf '%s\n' "$ver"
}

# The same kernel, whether or not one copy is signed for Secure Boot.
# Signing appends the certificate and changes twelve bytes of the PE
# header: the checksum and the entry that points at the certificate.
# Without this a signed /boot never matched its package, so every update
# built the initramfs twice and the recovery kernel was never saved.
kernel_boot_same_kernel() {
    local a="$1" b="$2" size_a size_b pe
    [ -f "$a" ] && [ -f "$b" ] || return 1
    cmp -s "$a" "$b" && return 0
    size_a="$(stat -c %s "$a")"
    size_b="$(stat -c %s "$b")"
    [ "$size_a" -ne "$size_b" ] || return 1
    [ "$size_a" -lt "$size_b" ] || size_a="$size_b"
    pe="$(od -An -tu4 -j60 -N4 "$a" 2>/dev/null | tr -d ' ')"
    [ -n "$pe" ] && [ "$pe" -gt 0 ] && [ "$pe" -lt 65536 ] || return 1
    [ "$(od -An -c -j"$pe" -N2 "$a" 2>/dev/null | tr -d ' ')" = PE ] || return 1
    # cmp exits 1 on any difference; the list is what counts.
    { cmp -l -n "$size_a" "$a" "$b" 2>/dev/null || true; } | awk -v pe="$pe" '
        { at = $1 - 1 - pe }
        at >= 88 && at < 92 { next }
        at >= 168 && at < 176 { next }
        { bad = 1; exit }
        END { exit bad }'
}

kernel_boot_same_file() {
    [ -n "$1" ] && [ -n "$2" ] && [ -f "$1" ] && [ -f "$2" ] && cmp -s "$1" "$2"
}

kernel_boot_boot_file() {
    local root="$1" rel="$2"
    rel="${rel#/}"
    [ -n "$rel" ] || return 0
    printf '%s\n' "$root/boot/$rel"
}

# systemd-boot prints title plus the version field, so a kernel-install
# entry shows up as "Arch Linux (7.x-zen…)". Drop that version and use
# the ModernOS name for the image the entry actually loads.
kernel_boot_set_title() {
    local conf="$1" title="$2" line wrote=0
    [ -f "$conf" ] || return 0
    : >"$conf.new"
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            title[[:space:]]*)
                if [ "$wrote" -eq 0 ]; then
                    printf 'title   %s\n' "$title" >>"$conf.new"
                    wrote=1
                fi
                ;;
            version[[:space:]]*) ;;
            *) printf '%s\n' "$line" >>"$conf.new" ;;
        esac
    done <"$conf"
    if [ "$wrote" -eq 0 ]; then
        printf 'title   %s\n' "$title" >>"$conf.new"
    fi
    mv -f "$conf.new" "$conf"
}

kernel_boot_remove_entry() {
    local root="$1" conf="$2" linux="$3" rel dir
    rm -f -- "$conf"
    case "$linux" in
        /*/*/*) ;;
        *) return 0 ;;
    esac
    rel="${linux#/}"
    dir="$root/boot/${rel%/linux}"
    case "$dir" in
        "$root/boot"/*/*) ;;
        *) return 0 ;;
    esac
    case "$dir" in
        */loader | */loader/* | */EFI | */EFI/* | */grub | */grub/* | */modern-keep | */modern-keep/*) return 0 ;;
    esac
    [ -d "$dir" ] && rm -rf -- "$dir"
}

# Versioned systemd-boot entries stay on the ESP after the package
# deletes that kernel's modules. Drop those so the menu cannot boot
# them. An entry the package titled "Arch Linux" is the same kernel as
# one of the ModernOS lines, or an older kernel kept so this boot can
# still start: name that one recovery, and name a fallback initramfs
# fallback. The version field is what appends the zen string.
kernel_boot_drop_stale() {
    local root="$1" entries conf base ver linux initrd kimg ifile keepimg kinit
    local running kver installed fallback title
    running="$(kernel_boot_running 2>/dev/null || true)"
    entries="$root/boot/loader/entries"
    [ -d "$entries" ] || return 0
    kver="$(kernel_boot_kver "$root" 2>/dev/null || true)"
    installed=""
    if [ -n "$kver" ] && [ -f "$root/usr/lib/modules/$kver/vmlinuz" ]; then
        installed="$root/usr/lib/modules/$kver/vmlinuz"
    fi
    fallback="$root/boot/initramfs-linux-zen-fallback.img"
    keepimg="$root/boot/modern-keep/vmlinuz"
    kinit="$root/boot/modern-keep/initramfs.img"
    shopt -s nullglob
    for conf in "$entries"/*.conf; do
        base="$(basename "$conf")"
        case "$base" in
            modern.conf | modern-fallback.conf | modern-keep.conf) continue ;;
        esac
        ver="$(kernel_boot_entry_version "$conf")"
        linux="$(kernel_boot_field linux "$conf")"
        [ -n "$ver" ] || continue
        case "$ver" in
            *..* | */*) continue ;;
        esac
        initrd="$(kernel_boot_last_initrd "$conf")"
        kimg="$(kernel_boot_boot_file "$root" "$linux")"
        ifile="$(kernel_boot_boot_file "$root" "$initrd")"
        title=""
        if kernel_boot_same_file "$ifile" "$fallback"; then
            if [ -f "$entries/modern-fallback.conf" ]; then
                kernel_boot_remove_entry "$root" "$conf" "$linux"
                continue
            fi
            title="ModernOS (fallback)"
        elif kernel_boot_same_kernel "$kimg" "$keepimg" && kernel_boot_same_file "$ifile" "$kinit"; then
            if [ -f "$entries/modern-keep.conf" ]; then
                kernel_boot_remove_entry "$root" "$conf" "$linux"
                continue
            fi
            title="ModernOS (recovery)"
        elif { kernel_boot_same_kernel "$kimg" "$installed" || kernel_boot_same_kernel "$kimg" "$root/boot/vmlinuz-linux-zen"; } \
            && [ -f "$entries/modern.conf" ]; then
            kernel_boot_remove_entry "$root" "$conf" "$linux"
            continue
        fi
        # The kernel this session booted must stay selectable until a
        # later boot has actually run the one we just installed.
        if [ -z "$title" ]; then
            if [ -n "${running:-}" ] && [ "$ver" = "$running" ]; then
                title="ModernOS (recovery)"
            elif [ -d "$root/usr/lib/modules/$ver" ]; then
                title="ModernOS (recovery)"
            else
                kernel_boot_remove_entry "$root" "$conf" "$linux"
                continue
            fi
        fi
        [ -n "$title" ] && kernel_boot_set_title "$conf" "$title"
    done
    shopt -u nullglob
}

# The current default's command line, including modern.conf. Skipping
# that file made the second kernel update rewrite the menu as `quiet`
# and drop the root device.
kernel_boot_cmdline() {
    local entries="$1" loader conf line def
    loader="$(dirname "$entries")/loader.conf"
    if [ -f "$loader" ]; then
        def="$(kernel_boot_field default "$loader")"
        def="${def%% *}"
        if [ -n "$def" ] && [ -f "$entries/$def" ]; then
            line="$(kernel_boot_field options "$entries/$def")"
            if [ -n "$line" ]; then
                printf '%s\n' "$line"
                return 0
            fi
        fi
    fi
    shopt -s nullglob
    for conf in "$entries"/*.conf; do
        case "$(basename "$conf")" in
            modern-keep.conf) continue ;;
        esac
        line="$(kernel_boot_field options "$conf")"
        if [ -n "$line" ]; then
            printf '%s\n' "$line"
            shopt -u nullglob
            return 0
        fi
    done
    shopt -u nullglob
    printf 'quiet\n'
}

kernel_boot_write_entry() {
    local root="$1" boot entries options ucode
    boot="$root/boot"
    entries="$boot/loader/entries"
    [ -f "$boot/vmlinuz-linux-zen" ] || return 1
    [ -f "$boot/initramfs-linux-zen.img" ] || return 1
    install -d -m 0755 "$entries" "$boot/loader"
    options="$(kernel_boot_cmdline "$entries")"
    {
        printf '%s\n' "title   ModernOS" "linux   /vmlinuz-linux-zen"
        for ucode in intel-ucode.img amd-ucode.img; do
            if [ -f "$boot/$ucode" ]; then
                printf 'initrd  /%s\n' "$ucode"
            fi
        done
        printf '%s\n' "initrd  /initramfs-linux-zen.img" "options $options"
    } >"$entries/modern.conf"
    if [ -f "$boot/initramfs-linux-zen-fallback.img" ]; then
        {
            printf '%s\n' "title   ModernOS (fallback)" "linux   /vmlinuz-linux-zen"
            for ucode in intel-ucode.img amd-ucode.img; do
                if [ -f "$boot/$ucode" ]; then
                    printf 'initrd  /%s\n' "$ucode"
                fi
            done
            printf '%s\n' "initrd  /initramfs-linux-zen-fallback.img" "options $options"
        } >"$entries/modern-fallback.conf"
    fi
    kernel_boot_arm "$root"
    kernel_boot_drop_stale "$root"
    kernel_boot_note "boot menu loads /vmlinuz-linux-zen"
}

# Try the new kernel once. Until that boot reaches userspace, the
# default stays the recovery kernel, so a kernel that cannot mount
# the disk does not become the only way in.
kernel_boot_set_default() {
    local boot="$1" entry="$2" conf
    conf="$boot/loader/loader.conf"
    if [ -f "$conf" ] && grep -q '^default[[:space:]]' "$conf"; then
        sed "s/^default[[:space:]].*/default ${entry}/" "$conf" >"$conf.new"
        mv "$conf.new" "$conf"
    else
        printf 'default %s\n' "$entry" >>"$conf"
    fi
}

kernel_boot_oneshot() {
    local root="$1" entry="$2" bin
    bin="${KERNEL_BOOT_BOOTCTL:-}"
    if [ -z "$bin" ]; then
        [ -z "$root" ] || return 1
        bin=bootctl
    fi
    command -v "$bin" >/dev/null 2>&1 || return 1
    "$bin" set-oneshot "$entry"
}

# Written only after the installed kernel has reached userspace.
# The installer must not create this: the first menu would then
# highlight "ModernOS (recovery)".
kernel_boot_confirmed_file() {
    printf '%s/var/lib/modern/boot-confirmed\n' "$(kernel_boot_root)"
}

kernel_boot_has_confirmed() {
    [ -s "$(kernel_boot_confirmed_file)" ]
}

kernel_boot_mark_confirmed() {
    local dest
    dest="$(kernel_boot_confirmed_file)"
    install -d -m 0755 "$(dirname "$dest")"
    printf '%s\n' "$(kernel_boot_boot_id)" >"$dest"
    chmod 0644 "$dest"
}

# After a proven boot, try a new kernel once and leave recovery selected
# if that boot never reaches userspace. A fresh install has no proven
# boot, so the menu starts on ModernOS.
kernel_boot_arm() {
    local root="$1" boot
    boot="$root/boot"
    if kernel_boot_has_confirmed \
        && [ -f "$boot/loader/entries/modern-keep.conf" ] \
        && kernel_boot_oneshot "$root" modern.conf; then
        kernel_boot_set_default "$boot" modern-keep.conf
        kernel_boot_note "next boot tries the new kernel once"
        return 0
    fi
    kernel_boot_set_default "$boot" modern.conf
}

# Promotes the new kernel to the default after it has actually booted.
kernel_boot_confirm() {
    local root run kver
    root="$(kernel_boot_root)"
    run="$(kernel_boot_running 2>/dev/null || true)"
    [ -n "$run" ] || return 0
    kver="$(kernel_boot_kver "$root" 2>/dev/null || true)"
    [ -n "$kver" ] && [ "$run" = "$kver" ] || return 0
    [ -f "$root/boot/loader/entries/modern.conf" ] || return 0
    [ -f "$root/boot/loader/loader.conf" ] || return 0
    kernel_boot_set_default "$root/boot" modern.conf
    kernel_boot_mark_confirmed
    kernel_boot_note "boot menu keeps /vmlinuz-linux-zen"
}

# A full boot partition must not stop the update before it has begun.
kernel_boot_backup() {
    [ -f "$1" ] || return 0
    cp -a "$1" "$1.bak" 2>/dev/null && return 0
    rm -f -- "${1:?}.bak"
    kernel_boot_note "no room to keep a copy of $(basename "$1")"
}

kernel_boot_restore() {
    local dest="$1"
    if [ -f "$dest.bak" ]; then
        mv "$dest.bak" "$dest"
    else
        rm -f -- "$dest"
    fi
}

# Without UEFI, /boot is a folder on the compressed root, and GRUB stops
# at a compressed kernel. The package hook copies the kernel by sharing
# its blocks, compressed ones too, so write such a file again as a plain one.
kernel_boot_uncompress() {
    local boot="$1" f
    [ -d "$boot/grub" ] && [ ! -d "$boot/loader" ] || return 0
    command -v filefrag >/dev/null 2>&1 || return 0
    for f in "$boot"/vmlinuz-linux-zen "$boot"/initramfs-linux-zen.img \
        "$boot"/initramfs-linux-zen-fallback.img "$boot"/intel-ucode.img "$boot"/amd-ucode.img; do
        [ -f "$f" ] || continue
        filefrag -v "$f" 2>/dev/null | grep -q encoded || continue
        rm -f -- "${f:?}.new"
        : >"$f.new"
        # Only an empty file takes the attribute. It also keeps it from
        # being compressed as it is written.
        chattr +C "$f.new" 2>/dev/null || true
        if cat "$f" >"$f.new" && cmp -s "$f" "$f.new"; then
            chmod --reference="$f" "$f.new"
            mv -f -- "$f.new" "$f"
            kernel_boot_note "stored $(basename "$f") uncompressed for GRUB"
        else
            rm -f -- "${f:?}.new"
        fi
    done
}

# Copy the installed vmlinuz over the boot menu's kernel and rebuild
# both images for that file, not for `uname -r`.
kernel_boot_reconcile() {
    local root kver src dest boot bin
    root="$(kernel_boot_root)"
    if ! kver="$(kernel_boot_kver "$root")"; then
        kernel_boot_note "no linux-zen module tree; nothing to boot"
        return 0
    fi
    if ! kernel_boot_esp_ready; then
        kernel_boot_note "/boot is not the boot partition; left the boot menu alone"
        return 0
    fi
    src="$root/usr/lib/modules/$kver/vmlinuz"
    boot="$root/boot"
    dest="$boot/vmlinuz-linux-zen"
    install -d -m 0755 "$boot"
    if [ ! -f "$dest" ] || ! kernel_boot_same_kernel "$src" "$dest" \
        || [ ! -f "$boot/initramfs-linux-zen.img" ] \
        || [ ! -f "$boot/initramfs-linux-zen-fallback.img" ]; then
        kernel_boot_backup "$dest"
        kernel_boot_backup "$boot/initramfs-linux-zen.img"
        kernel_boot_backup "$boot/initramfs-linux-zen-fallback.img"
        bin="${KERNEL_BOOT_MKINITCPIO:-mkinitcpio}"
        if ! install -m 0644 "$src" "$dest" \
            || ! "$bin" -k "$dest" -g "$boot/initramfs-linux-zen.img" \
            || ! "$bin" -k "$dest" -S autodetect -g "$boot/initramfs-linux-zen-fallback.img"; then
            kernel_boot_restore "$dest"
            kernel_boot_restore "$boot/initramfs-linux-zen.img"
            kernel_boot_restore "$boot/initramfs-linux-zen-fallback.img"
            # Without room for a backup nothing came back. The recovery
            # kernel is a complete pair of its own.
            if { [ ! -f "$dest" ] || [ ! -f "$boot/initramfs-linux-zen.img" ]; } \
                && [ -f "$boot/loader/entries/modern-keep.conf" ]; then
                kernel_boot_set_default "$boot" modern-keep.conf
            fi
            kernel_boot_fail "initramfs for $kver was not built; the previous boot files were put back"
            return 1
        fi
        rm -f -- "$dest.bak" "$boot/initramfs-linux-zen.img.bak" "$boot/initramfs-linux-zen-fallback.img.bak"
        kernel_boot_note "built the initramfs for $kver"
    fi
    kernel_boot_uncompress "$boot"
    # GRUB reads the stable filenames itself. systemd-boot needs an
    # entry, and it must be the default or the old versioned one wins.
    if [ -d "$boot/loader" ] || { [ -z "$root" ] && [ -d /sys/firmware/efi ]; }; then
        kernel_boot_write_entry "$root" || return 1
    fi
    # The package update removes the running kernel's modules before
    # the next reboot. Record that the menu already loads this kernel
    # so that gap is not offered as another repair.
    kernel_boot_mark_ready
}

kernel_boot_write_ready() {
    local dest="$1" kver="$2" id="$3"
    install -d -m 0755 "$(dirname "$dest")"
    printf '%s\n%s\n' "$kver" "$id" >"$dest"
    chmod 0644 "$dest"
}

kernel_boot_mark_ready() {
    local root kver id uid home
    root="$(kernel_boot_root)"
    kver="$(kernel_boot_kver "$root" 2>/dev/null || true)"
    [ -n "$kver" ] || return 0
    id="$(kernel_boot_boot_id)"
    kernel_boot_write_ready "$root/var/lib/modern/boot-ready" "$kver" "$id"
    # The settings check runs as the session user. A root-only stamp
    # would leave the repair card up on an account that cannot read it.
    [ -z "$root" ] || return 0
    uid="${PKEXEC_UID:-${SUDO_UID:-}}"
    [ -n "$uid" ] && [ "$uid" != 0 ] || return 0
    home="$(getent passwd "$uid" | cut -d: -f6 || true)"
    [ -n "$home" ] || return 0
    kernel_boot_write_ready "$home/.local/state/modern/boot-ready" "$kver" "$id"
    chown "$uid:$uid" "$home/.local/state/modern/boot-ready" 2>/dev/null || true
}

# The default entry already loads the installed kernel. systemd-boot on
# a laptop keeps that as a versioned entry under the machine id, not
# only as modern.conf.
kernel_boot_menu_matches_installed() {
    local root kver dest def entry linux rel img
    root="$(kernel_boot_root)"
    kver="$(kernel_boot_kver "$root" 2>/dev/null || true)"
    [ -n "$kver" ] || return 1
    [ -r "$root/usr/lib/modules/$kver/vmlinuz" ] || return 1
    [ -r "$root/boot/loader/loader.conf" ] || return 1
    dest="$root/boot/vmlinuz-linux-zen"
    def="$(kernel_boot_field default "$root/boot/loader/loader.conf")"
    def="${def%% *}"
    case "$def" in
        modern.conf | modern-fallback.conf | modern-keep.conf)
            [ -r "$dest" ] && kernel_boot_same_kernel "$root/usr/lib/modules/$kver/vmlinuz" "$dest"
            return
            ;;
    esac
    entry="$root/boot/loader/entries/$def"
    [ -r "$entry" ] || return 1
    linux="$(kernel_boot_field linux "$entry")"
    [ -n "$linux" ] || return 1
    rel="${linux#/}"
    img="$root/boot/$rel"
    [ -r "$img" ] && kernel_boot_same_kernel "$root/usr/lib/modules/$kver/vmlinuz" "$img"
}

# The session copy of the boot stamp. A root update has no HOME; the
# account that started it is PKEXEC_UID or SUDO_UID.
kernel_boot_session_ready() {
    local uid home
    if [ -n "${XDG_STATE_HOME:-}" ]; then
        printf '%s\n' "$XDG_STATE_HOME/modern/boot-ready"
        return 0
    fi
    uid="${PKEXEC_UID:-${SUDO_UID:-}}"
    if [ -n "$uid" ] && [ "$uid" != 0 ]; then
        home="$(getent passwd "$uid" | cut -d: -f6 || true)"
    elif [ -n "${HOME:-}" ] && [ "$(id -u)" -ne 0 ]; then
        home="$HOME"
    fi
    [ -n "${home:-}" ] || return 1
    printf '%s\n' "$home/.local/state/modern/boot-ready"
}

# True when this boot already pointed the menu at the installed kernel.
kernel_boot_ready_for_this_boot() {
    local root kver id file ready_kver ready_id session
    root="$(kernel_boot_root)"
    kver="$(kernel_boot_kver "$root" 2>/dev/null || true)"
    [ -n "$kver" ] || return 1
    id="$(kernel_boot_boot_id)"
    [ -n "$id" ] || return 1
    local files=("$root/var/lib/modern/boot-ready")
    if [ -z "$root" ]; then
        session="$(kernel_boot_session_ready 2>/dev/null || true)"
        [ -n "$session" ] && files+=("$session")
    fi
    for file in "${files[@]}"; do
        [ -r "$file" ] || continue
        ready_kver="$(sed -n '1p' "$file" | tr -d '[:space:]')"
        ready_id="$(sed -n '2p' "$file" | tr -d '[:space:]')"
        if [ "$ready_kver" = "$kver" ] && [ "$ready_id" = "$id" ]; then
            return 0
        fi
    done
    return 1
}

# Kernel and initramfs of the recovery entry, both or neither.
kernel_boot_keep_pair() {
    local kimg="$1" initrd="$2" dir="$3"
    install -d -m 0755 "$dir" || return 1
    if cp -a "$kimg" "$dir/vmlinuz.new" 2>/dev/null \
        && cp -a "$initrd" "$dir/initramfs.img.new" 2>/dev/null; then
        mv -f "$dir/vmlinuz.new" "$dir/vmlinuz" && mv -f "$dir/initramfs.img.new" "$dir/initramfs.img"
        return
    fi
    rm -f -- "$dir/vmlinuz.new" "$dir/initramfs.img.new"
    return 1
}

kernel_boot_last_initrd() {
    local file="$1" line rel=""
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            initrd[[:space:]]*)
                rel="${line#initrd}"
                rel="$(printf '%s\n' "$rel" | sed 's/^[[:space:]]*//')"
                ;;
        esac
    done <"$file"
    printf '%s\n' "$rel"
}

# The image this session booted, plus the initramfs that mounted root.
kernel_boot_booted_files() {
    local root="$1" run="$2" boot entries conf ver linux rel initrd
    boot="$root/boot"
    if [ -f "$boot/vmlinuz-linux-zen" ] \
        && [ -f "$root/usr/lib/modules/$run/vmlinuz" ] \
        && kernel_boot_same_kernel "$root/usr/lib/modules/$run/vmlinuz" "$boot/vmlinuz-linux-zen" \
        && [ -f "$boot/initramfs-linux-zen.img" ]; then
        printf '%s\n%s\n' "$boot/vmlinuz-linux-zen" "$boot/initramfs-linux-zen.img"
        return 0
    fi
    entries="$boot/loader/entries"
    [ -d "$entries" ] || return 1
    shopt -s nullglob
    for conf in "$entries"/*.conf; do
        case "$(basename "$conf")" in
            modern-keep.conf) continue ;;
        esac
        ver="$(kernel_boot_entry_version "$conf")"
        [ "$ver" = "$run" ] || continue
        linux="$(kernel_boot_field linux "$conf")"
        [ -n "$linux" ] || continue
        rel="${linux#/}"
        [ -f "$boot/$rel" ] || continue
        initrd="$(kernel_boot_last_initrd "$conf")"
        initrd="${initrd#/}"
        [ -n "$initrd" ] && [ -f "$boot/$initrd" ] || continue
        printf '%s\n%s\n' "$boot/$rel" "$boot/$initrd"
        shopt -u nullglob
        return 0
    done
    shopt -u nullglob
    return 1
}

kernel_boot_healthy() {
    local root run
    root="$(kernel_boot_root)"
    run="$(kernel_boot_running 2>/dev/null || true)"
    [ -n "$run" ] || return 1
    [ -f "$root/usr/lib/modules/$run/vmlinuz" ]
}

kernel_boot_write_keep() {
    local root="$1" boot entries options ucode
    boot="$root/boot"
    entries="$boot/loader/entries"
    [ -f "$boot/modern-keep/vmlinuz" ] || return 0
    [ -f "$boot/modern-keep/initramfs.img" ] || return 0
    install -d -m 0755 "$entries" "$boot/loader"
    options="$(kernel_boot_cmdline "$entries")"
    {
        printf '%s\n' "title   ModernOS (recovery)" "linux   /modern-keep/vmlinuz"
        for ucode in intel-ucode.img amd-ucode.img; do
            if [ -f "$boot/$ucode" ]; then
                printf 'initrd  /%s\n' "$ucode"
            fi
        done
        printf '%s\n' "initrd  /modern-keep/initramfs.img" "options $options"
    } >"$entries/modern-keep.conf"
}

# Copy the kernel that is running now to a path mkinitcpio's remove
# hook does not know. A cut-off upgrade deletes the preset's images
# before it writes the new ones; this copy is what still boots.
kernel_boot_shelter() {
    local root run boot pair kimg initrd
    root="$(kernel_boot_root)"
    if ! kernel_boot_esp_ready; then
        return 0
    fi
    if ! kernel_boot_healthy; then
        kernel_boot_note "this boot has no modules; leaving the recovery kernel in place"
        return 0
    fi
    run="$(kernel_boot_running)"
    boot="$root/boot"
    pair="$(kernel_boot_booted_files "$root" "$run" 2>/dev/null || true)"
    kimg="$(printf '%s\n' "$pair" | sed -n '1p')"
    initrd="$(printf '%s\n' "$pair" | sed -n '2p')"
    [ -n "$kimg" ] && [ -f "$kimg" ] && [ -n "$initrd" ] && [ -f "$initrd" ] || return 0
    if [ ! -f "$boot/modern-keep/vmlinuz" ] || [ ! -f "$boot/modern-keep/initramfs.img" ] \
        || ! cmp -s "$kimg" "$boot/modern-keep/vmlinuz" \
        || ! cmp -s "$initrd" "$boot/modern-keep/initramfs.img"; then
        if ! kernel_boot_keep_pair "$kimg" "$initrd" "$boot/modern-keep"; then
            # The kernel kept so far is older than the one running now.
            rm -f -- "$boot/modern-keep/vmlinuz" "$boot/modern-keep/initramfs.img"
            if ! kernel_boot_keep_pair "$kimg" "$initrd" "$boot/modern-keep"; then
                rm -f -- "$boot/loader/entries/modern-keep.conf"
                kernel_boot_note "the boot partition is full; no recovery kernel this time"
                return 0
            fi
        fi
        kernel_boot_note "recovery kernel is the one running now ($run)"
    fi
    if [ -d "$boot/loader" ] || { [ -z "$root" ] && [ -d /sys/firmware/efi ]; }; then
        kernel_boot_write_keep "$root"
    fi
}

# True when the next boot would not load the installed linux-zen, or
# the previous update was cut off. /boot is often unreadable here, so
# a permission error is not treated as a broken menu.
kernel_boot_needs_repair() {
    local root run preset kver dest def ver
    root="$(kernel_boot_root)"
    if [ -s "$root/var/lib/modern/update-snapshot" ]; then
        return 0
    fi
    run="$(kernel_boot_running 2>/dev/null || true)"
    # A finished kernel upgrade deletes the modules of the kernel this
    # session booted. That is not a broken menu when this same boot
    # already wrote the installed kernel into it.
    if [ -n "$run" ] && [ ! -e "$root/usr/lib/modules/$run" ]; then
        if ! kernel_boot_ready_for_this_boot && ! kernel_boot_menu_matches_installed; then
            return 0
        fi
    fi
    preset="$root/etc/mkinitcpio.d/linux-zen.preset"
    if [ -f "$preset" ] && [ -r "$preset" ] \
        && ! grep -q '^ALL_kver="/boot/vmlinuz-linux-zen"[[:space:]]*$' "$preset"; then
        return 0
    fi
    if ! kver="$(kernel_boot_kver "$root" 2>/dev/null)"; then
        return 1
    fi
    dest="$root/boot/vmlinuz-linux-zen"
    if [ -r "$dest" ] && [ -r "$root/usr/lib/modules/$kver/vmlinuz" ] \
        && ! kernel_boot_same_kernel "$root/usr/lib/modules/$kver/vmlinuz" "$dest"; then
        return 0
    fi
    if [ -r "$dest" ] && [ ! -f "$root/boot/initramfs-linux-zen.img" ]; then
        return 0
    fi
    if [ -r "$root/boot/loader/loader.conf" ]; then
        def="$(kernel_boot_field default "$root/boot/loader/loader.conf")"
        def="${def%% *}"
        case "$def" in
            "" | modern.conf | modern-fallback.conf | modern-keep.conf) ;;
            *)
                if [ -r "$root/boot/loader/entries/$def" ]; then
                    ver="$(kernel_boot_field version "$root/boot/loader/entries/$def")"
                    if [ -n "$ver" ] && [ ! -d "$root/usr/lib/modules/$ver" ]; then
                        return 0
                    fi
                fi
                ;;
        esac
    fi
    return 1
}

kernel_boot_apply() {
    if [ "${DRY_RUN:-0}" = 1 ]; then
        kernel_boot_note "would pin the preset and boot the installed kernel"
        return 0
    fi
    if [ -z "${KERNEL_BOOT_ROOT:-}" ] && [ "$(id -u)" -ne 0 ]; then
        sudo /usr/bin/bash "$(kernel_boot_self)" apply
        return
    fi
    kernel_boot_prepare
    kernel_boot_reconcile
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    cmd="${1:-}"
    case "$cmd" in
        preset | boot)
            # NeedsTargets feeds the hook the package paths. Drain them
            # so a long list cannot fill the pipe and stall pacman.
            cat >/dev/null || true
            KERNEL_BOOT_HOOK=1
            export KERNEL_BOOT_HOOK
            if [ "$cmd" = preset ]; then
                kernel_boot_prepare
            else
                kernel_boot_reconcile
            fi
            ;;
        apply)
            kernel_boot_apply
            ;;
        confirm)
            kernel_boot_confirm
            ;;
        *)
            printf 'usage: kernel-boot.sh preset|boot|apply|confirm\n' >&2
            exit 2
            ;;
    esac
fi
