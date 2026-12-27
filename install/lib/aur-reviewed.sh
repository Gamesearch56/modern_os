#!/usr/bin/env bash
# The AUR packages every ModernOS has are built from the reviewed recipes
# in install/aur, never from the AUR itself (install/aur/README.md).
# Source, never execute directly.

AUR_REVIEWED_DIR="${AUR_REVIEWED_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../aur" && pwd)}"

aur_reviewed() { [ -f "$AUR_REVIEWED_DIR/$1/PKGBUILD" ]; }

# Reviewed packages this computer has under that very name.
aur_reviewed_installed() {
    local dir name
    for dir in "$AUR_REVIEWED_DIR"/*/; do
        name="$(basename "$dir")"
        [ "$(pacman -Qq "$name" 2>/dev/null || true)" = "$name" ] && printf '%s\n' "$name"
    done
    return 0
}

aur_reviewed_version() {
    awk -F' = ' '$1 ~ /pkgver$/ {v=$2} $1 ~ /pkgrel$/ {r=$2} END {print v "-" r}' \
        "$AUR_REVIEWED_DIR/$1/.SRCINFO"
}

# Copy the recipe to a folder makepkg may write to. Prints it.
aur_reviewed_copy() {
    local work
    work="$(mktemp -d)" || return 1
    cp -a "$AUR_REVIEWED_DIR/$1/." "$work/"
    printf '%s\n' "$work"
}

# Build and install one package. A terminal answers sudo; without one
# (Settings → Update) yay asks through pkexec.
aur_reviewed_install() {
    local name="$1" work rc=0
    work="$(aur_reviewed_copy "$name")" || return 1
    if [ -n "${MODERN_ROOT_PLAN:-}" ]; then
        yay -Bi "$work" --noconfirm --sudo pkexec || rc=$?
    else
        makepkg --dir "$work" -si --noconfirm || rc=$?
    fi
    rm -rf "${work:?}"
    return "$rc"
}

# Bring installed ones to the reviewed version. A failed build keeps the
# old package and must not stop the update.
aur_reviewed_update() {
    local name have want
    # The list comes on fd 3: sudo and makepkg read the terminal.
    while IFS= read -r name <&3; do
        [ -n "$name" ] || continue
        have="$(pacman -Q "$name" 2>/dev/null | awk '{print $2}')"
        want="$(aur_reviewed_version "$name")"
        [ "$(vercmp "$want" "$have")" -gt 0 ] || continue
        printf '%s %s -> %s\n' "$name" "$have" "$want"
        aur_reviewed_install "$name" 3<&- \
            || printf 'WARN %s was not updated\n' "$name" >&2
    done 3< <(aur_reviewed_installed)
}
