#!/usr/bin/env bash
# Package manifest parsing + install helpers. Source, never execute
# directly. Depends on log.sh and ui.sh being sourced first.

# shellcheck source=wifi-wl.sh
source "$(dirname "${BASH_SOURCE[0]}")/wifi-wl.sh"
# shellcheck source=aur-reviewed.sh
source "$(dirname "${BASH_SOURCE[0]}")/aur-reviewed.sh"

# Strips full-line and trailing '#' comments, blank lines, and whitespace.
# Manifest lines look like "package   # why it's here".
parse_manifest() {
    local file="$1"
    [ -f "$file" ] || return 0
    sed -E 's/#.*$//' "$file" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//; s/\r$//' | grep -v '^$' || true
}

# Reads all manifests matching a glob (e.g. "*.txt" for native, "*.aur.txt"
# for AUR) across the given layer files, deduplicated.
collect_packages() {
    local pattern="$1"; shift
    local files=("$@")
    for f in "${files[@]}"; do
        # $pattern is a glob (*.txt / *.aur.txt), not a literal.
        # shellcheck disable=SC2053
        [[ "$f" == $pattern ]] && parse_manifest "$f"
    done | sort -u
}

# Settings → Update runs install.sh without a terminal, where every sudo
# would fail. MODERN_ROOT_PLAN names a file the update's single pkexec
# (scripts/update-apply.sh --root-plan) executes as root afterwards:
# `pkg NAME` per missing package, `greetd` for the login screen,
# `splash` for the boot loader, `nvidia-stray` for gpu-stray.sh,
# `live-leftovers` for live-leftovers.sh.
defer_native() {
    local missing=() p
    # pacman -T is content with foo-bin for foo, so name those as well.
    mapfile -t missing < <({ pacman -T "$@" 2>/dev/null || true; aur_bin_leftovers "$@"; } | sort -u)
    for p in "${missing[@]}"; do
        [ -n "$p" ] && printf 'pkg %s\n' "$p" >>"$MODERN_ROOT_PLAN"
    done
    if [ ${#missing[@]} -gt 0 ]; then
        log_info "deferred ${#missing[@]} package(s) to the update's root step: ${missing[*]}"
    else
        log_ok "native packages already installed"
    fi
}

bootstrap_yay() {
    [ "${DOTFILES_ONLY:-0}" -eq 1 ] && return 0
    if command -v yay >/dev/null 2>&1; then
        log_ok "yay already installed"
        return 0
    fi
    log_info "Bootstrapping yay (AUR helper)..."
    run aur_reviewed_install yay-bin
    log_ok "yay installed"
}

# default-apps.json is read with jq before the base layer that ships jq
# is installed, and the live ISO root that becomes the target had no jq.
# Installed directly, not deferred: the manifest is read right after.
ensure_jq() {
    command -v jq >/dev/null 2>&1 && return 0
    if [ "${DRY_RUN:-0}" -eq 1 ]; then
        log_warn "jq missing — a real run installs it before reading default-apps.json"
        return 1
    fi
    log_info "Installing jq to read the package manifests"
    if [ -n "${MODERN_PACMAN_NOSANDBOX:-}" ]; then
        run sudo pacman --disable-sandbox -S --needed --noconfirm jq
    else
        run sudo pacman -S --needed --noconfirm jq
    fi
}

# Packages that Arch has now, but that sit here as the AUR's foo-bin.
aur_bin_leftovers() {
    local have p
    have="$(pacman -Qq 2>/dev/null || true)"
    for p in "$@"; do
        grep -qxF -- "$p-bin" <<<"$have" && printf '%s\n' "$p"
    done
    return 0
}

install_native() {
    local pkgs=("$@") providers=() rest=() p
    [ "${DOTFILES_ONLY:-0}" -eq 1 ] && return 0
    [ ${#pkgs[@]} -eq 0 ] && return 0
    if [ -n "${MODERN_ROOT_PLAN:-}" ] && [ "$DRY_RUN" -eq 0 ]; then
        defer_native "${pkgs[@]}"
        return 0
    fi
    log_info "Installing ${#pkgs[@]} native package(s): ${pkgs[*]}"
    # ffmpeg depends on virtual `jack`; pipewire-pulse replaces
    # pulseaudio. --noconfirm answers No to "Remove jack2?".
    run sudo pacman -Rdd --noconfirm \
        jack2 jack2-dbus lib32-jack2 \
        pulseaudio pulseaudio-bluetooth pulseaudio-jack \
        pipewire-media-session || true
    for p in "${pkgs[@]}"; do
        case "$p" in
            pipewire|pipewire-alsa|pipewire-jack|pipewire-pulse|wireplumber)
                providers+=("$p") ;;
            *) rest+=("$p") ;;
        esac
    done
    # --noconfirm answers No to "Remove matugen-bin?" and ends the whole
    # transaction. --ask 4 turns that one answer around.
    while IFS= read -r p; do
        [ -z "$p" ] || run sudo pacman -S --needed --noconfirm --ask 4 "$p"
    done < <(aur_bin_leftovers "${rest[@]}")
    if [ -n "${MODERN_PACMAN_NOSANDBOX:-}" ]; then
        if [ ${#providers[@]} -gt 0 ]; then
            run sudo pacman --disable-sandbox -S --needed --noconfirm "${providers[@]}"
        fi
        [ ${#rest[@]} -eq 0 ] && return 0
        run sudo pacman --disable-sandbox -S --needed --noconfirm "${rest[@]}"
    else
        if [ ${#providers[@]} -gt 0 ]; then
            run sudo pacman -S --needed --noconfirm "${providers[@]}"
        fi
        [ ${#rest[@]} -eq 0 ] && return 0
        run sudo pacman -S --needed --noconfirm "${rest[@]}"
    fi
}

# True when the local db already has this AUR name, or the source
# package that conflicts with a requested *-bin (bibata-cursor-theme vs
# bibata-cursor-theme-bin).
aur_pkg_present() {
    local p="$1"
    pacman -Qq "$p" >/dev/null 2>&1 && return 0
    case "$p" in
        *-bin)
            pacman -Qq "${p%-bin}" >/dev/null 2>&1 && return 0
            ;;
    esac
    return 1
}

install_aur() {
    local requested=("$@") pkgs=() p
    [ "${DOTFILES_ONLY:-0}" -eq 1 ] && return 0
    [ ${#requested[@]} -eq 0 ] && return 0
    # yay -S --needed still hits aur.archlinux.org. Skip names already
    # in the local db (ISO squashfs already has m0 AUR packages), and
    # skip *-bin when the source name is installed — they conflict.
    for p in "${requested[@]}"; do
        if aur_pkg_present "$p"; then
            if ! pacman -Qq "$p" >/dev/null 2>&1; then
                log_ok "AUR $p satisfied by ${p%-bin}"
            fi
            continue
        fi
        pkgs+=("$p")
    done
    if [ ${#pkgs[@]} -eq 0 ]; then
        log_ok "AUR packages already installed"
        return 0
    fi
    if [ -n "${MODERN_SKIP_AUR:-}" ]; then
        log_warn "skipping AUR (${#pkgs[@]} not installed): ${pkgs[*]}"
        return 0
    fi
    log_info "Installing ${#pkgs[@]} AUR package(s): ${pkgs[*]}"
    requested=("${pkgs[@]}")
    pkgs=()
    for p in "${requested[@]}"; do
        if ! aur_reviewed "$p"; then
            pkgs+=("$p")
        elif [ -n "${MODERN_ROOT_PLAN:-}" ]; then
            # A failed build must not stop the release behind it.
            run aur_reviewed_install "$p" || log_warn "AUR package not installed: $p"
        else
            run aur_reviewed_install "$p"
        fi
    done
    [ ${#pkgs[@]} -gt 0 ] || return 0
    if [ -n "${MODERN_ROOT_PLAN:-}" ]; then
        # yay refuses to run as root, so AUR cannot join the root plan.
        run yay -S --needed --noconfirm --sudo pkexec "${pkgs[@]}" \
            || log_warn "AUR packages not installed: ${pkgs[*]}"
        return 0
    fi
    run yay -S --needed --noconfirm "${pkgs[@]}"
}

install_flatpak() {
    local ids=("$@")
    [ ${#ids[@]} -eq 0 ] && return 0
    command -v flatpak >/dev/null 2>&1 || { log_warn "flatpak not installed, skipping ${#ids[@]} app(s)"; return 0; }
    log_info "Installing ${#ids[@]} flatpak(s): ${ids[*]}"
    run flatpak install -y --noninteractive flathub "${ids[@]}"
}

# CPU vendor for 00-hw-cpu-*. Override with --cpu.
detect_cpu() {
    local cpu
    cpu="$(awk -F: '/^vendor_id/{gsub(/^[ \t]+/, "", $2); print $2; exit}' /proc/cpuinfo 2>/dev/null || true)"
    if printf '%s' "$cpu" | grep -qi intel; then
        printf 'intel\n'
        return
    fi
    printf 'amd\n'
}

# GPU class for 00-hw-gpu-*. Override with --hw / --gpu.
detect_gpu() {
    local gpu
    gpu="$(lspci 2>/dev/null | awk 'BEGIN{IGNORECASE=1} /VGA compatible controller|3D controller/{print; exit}')"
    if printf '%s' "$gpu" | grep -qi nvidia; then
        printf 'nvidia\n'
        return
    fi
    if printf '%s' "$gpu" | grep -qi 'intel'; then
        printf 'intel\n'
        return
    fi
    printf 'amd\n'
}

# Turing+ vs Maxwell/Pascal/Volta. Uses lspci chip names, not board names.
detect_nvidia_family() {
    local gpu
    gpu="$(lspci 2>/dev/null | awk 'BEGIN{IGNORECASE=1} /VGA compatible controller|3D controller/{print; exit}')"
    if printf '%s' "$gpu" | grep -Eqi 'TU1|TU2|GA1|AD1|GB2|GTX 16|RTX'; then
        printf 'nvidia\n'
        return
    fi
    if printf '%s' "$gpu" | grep -Eqi 'GM1|GM2|GP1|GV1|GK|GF'; then
        printf 'nvidia-legacy\n'
        return
    fi
    printf 'nvidia\n'
}

# Same PCI ids as wifi-wl.sh. sysfs, not lspci: a fresh install has no
# pciutils yet, and a missing lspci would skip the driver entirely.
detect_wifi_wl() {
    wifi_needs_wl
}

# Legacy single-token helper (cpu-or-gpu). Prefer detect_cpu + detect_gpu.
detect_hw() {
    local gpu
    gpu="$(detect_gpu)"
    if [ "$gpu" = "nvidia" ]; then
        printf 'nvidia\n'
        return
    fi
    detect_cpu
}
