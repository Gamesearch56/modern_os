#!/usr/bin/env bash
# Compare the reviewed recipes in install/aur with the AUR.
#   aur-review.sh [check [NAME]]  difference of every changed recipe; exit 1 if any
#   aur-review.sh accept NAME     take over the AUR's recipe after reading it
# Building and installing only ever uses install/aur (its README.md).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIR="${AUR_REVIEWED_DIR:-$ROOT/install/aur}"
# Test seam: a folder of git repositories instead of the AUR.
AUR="${AUR_REVIEW_URL:-https://aur.archlinux.org}"

die() { printf 'aur-review: ERROR: %s\n' "$*" >&2; exit 2; }
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP:?}"' EXIT

fetch() {
    git clone -q "$AUR/$1.git" "$TMP/$1" 2>"$TMP/err" || die "could not fetch $1: $(tail -n 1 "$TMP/err")"
}

check() {
    local dir name old new changed=0
    for dir in "$DIR"/*/; do
        name="$(basename "$dir")"
        [ -z "${1:-}" ] || [ "$1" = "$name" ] || continue
        old="$(cat "$dir/REVIEWED")"
        fetch "$name"
        new="$(git -C "$TMP/$name" rev-parse HEAD)"
        if [ "$old" = "$new" ]; then
            printf 'aur-review: %s is unchanged\n' "$name"
            continue
        fi
        changed=1
        printf 'aur-review: %s changed in the AUR (%s -> %s)\n' "$name" "${old:0:12}" "${new:0:12}"
        if git -C "$TMP/$name" cat-file -e "$old^{commit}" 2>/dev/null; then
            git -C "$TMP/$name" --no-pager log --format='  %cs %an: %s' "$old..$new"
            git -C "$TMP/$name" --no-pager diff "$old" "$new" -- . ':!.SRCINFO'
        else
            printf '  WARNING: the reviewed commit is gone from the history; read the whole recipe\n'
            cat "$TMP/$name/PKGBUILD"
        fi
    done
    return "$changed"
}

# A git source without a commit builds whatever is newest that day. Name
# the commit this recipe's own version stands for.
pin_git_source() {
    local dir="$1" url short full
    url="$(sed -nE 's/^\tsource = (.*::)?git\+(https:[^#]+)$/\2/p' "$dir/.SRCINFO")"
    [ -n "$url" ] || return 0
    [ "$(wc -l <<<"$url")" -eq 1 ] || die "more than one git source; pin them by hand"
    short="$(sed -nE 's/^\tpkgver = .*\.g?([0-9a-f]{7,40})$/\1/p' "$dir/.SRCINFO")"
    [ -n "$short" ] || die "no commit in the version; pin $url by hand"
    git clone -q --bare "$url" "$TMP/source"
    full="$(git -C "$TMP/source" rev-parse --verify "$short^{commit}")" || die "$url has no commit $short"
    sed -i "s|git+$url|&#commit=$full|" "$dir/PKGBUILD" "$dir/.SRCINFO"
    grep -Fq "#commit=$full" "$dir/PKGBUILD" || die "could not pin $url in the PKGBUILD"
}

accept() {
    local name="$1"
    [[ "$name" =~ ^[a-z0-9][a-z0-9.+_-]*$ ]] || die "accept needs a package name"
    fetch "$name"
    mkdir -p "$DIR/$name"
    cp "$TMP/$name/PKGBUILD" "$TMP/$name/.SRCINFO" "$DIR/$name/"
    pin_git_source "$DIR/$name"
    git -C "$TMP/$name" rev-parse HEAD >"$DIR/$name/REVIEWED"
    printf 'aur-review: %s now follows AUR commit %s; commit install/aur/%s\n' \
        "$name" "$(cut -c1-12 "$DIR/$name/REVIEWED")" "$name"
}

case "${1:-check}" in
    check) check "${2:-}" ;;
    accept) accept "${2:-}" ;;
    *) die "usage: aur-review.sh [check [NAME] | accept NAME]" ;;
esac
