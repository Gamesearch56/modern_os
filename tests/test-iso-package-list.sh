#!/usr/bin/env bash
# mkarchiso keeps leftover spaces after s/#.*// as the pacman target.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../scripts/lib/iso-aur-repo.sh
source "$ROOT/scripts/lib/iso-aur-repo.sh"

FAIL=0
err() { printf 'test-iso-package-list: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-iso-package-list: ok %s\n' "$*"; }

TMP="$(mktemp -d)"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT
log() { printf 'iso-build: %s\n' "$*" >&2; }

printf '%s\n' \
    'hyprland' \
    'calamares                       # AUR — built into a local repo' \
    '# comment only' \
    'networkmanager' \
    'calamares' \
    >"$TMP/list"

iso_sanitize_package_list "$TMP/list"

got="$(cat "$TMP/list")"
expected="$(printf '%s\n' hyprland calamares networkmanager)"
if [ "$got" = "$expected" ]; then
    ok "strips inline comments, spaces, and duplicates"
else
    err "expected packed names, got: $(printf '%q' "$got")"
fi

if grep -q '[[:space:]]' "$TMP/list"; then
    err "sanitized list still has whitespace"
else
    ok "no leftover whitespace"
fi

# A cached AUR build is reused only while its dependencies keep their
# repo version (a kpmcore soname bump broke the cached Calamares).
mkdir -p "$TMP/bin" "$TMP/pkg"
printf 'pkgbase = demo\n\tdepends = kpmcore>=24\n\tdepends = qt6-base\n\tmakedepends = cmake\n' >"$TMP/pkg/.SRCINFO"
printf 'pkgname=demo\n' >"$TMP/pkg/PKGBUILD"
# shellcheck disable=SC2016 # the stub expands its own variables
printf '#!/usr/bin/env bash\n[ "$2" = -- ] && shift\ncase "$2" in kpmcore) echo "Version         : ${KPM:-25.08.0-1}";; qt6-base) echo "Version         : 6.12.1-1";; *) exit 1;; esac\n' >"$TMP/bin/pacman"
chmod +x "$TMP/bin/pacman"
deps="$(PATH="$TMP/bin:$PATH" iso_aur_dep_versions "$TMP/pkg")"
one="$(PATH="$TMP/bin:$PATH" iso_aur_pkg_stamp "$TMP/pkg" demo)"
two="$(KPM=26.12.0-1 PATH="$TMP/bin:$PATH" iso_aur_pkg_stamp "$TMP/pkg" demo)"
if [ "$deps" = "$(printf 'kpmcore 25.08.0-1\nqt6-base 6.12.1-1')" ] && [ "$one" != "$two" ] \
    && [ "$one" = "$(PATH="$TMP/bin:$PATH" iso_aur_pkg_stamp "$TMP/pkg" demo)" ]; then
    ok "a dependency update rebuilds the cached AUR package"
else
    err "AUR stamp must follow dependency versions: deps=$deps one=$one two=$two"
fi

mkdir -p "$TMP/repo" "$TMP/cache"
printf 'new-bytes\n' >"$TMP/repo/yay-bin-13.1.0-1-x86_64.pkg.tar.zst"
printf 'old-bytes\n' >"$TMP/cache/yay-bin-13.1.0-1-x86_64.pkg.tar.zst"
printf 'sig\n' >"$TMP/cache/yay-bin-13.1.0-1-x86_64.pkg.tar.zst.sig"
printf 'same\n' >"$TMP/repo/matugen-bin-4.2.0-1-x86_64.pkg.tar.zst"
cp "$TMP/repo/matugen-bin-4.2.0-1-x86_64.pkg.tar.zst" \
    "$TMP/cache/matugen-bin-4.2.0-1-x86_64.pkg.tar.zst"
ISO_PKG_CACHE="$TMP/cache" iso_drop_stale_pkg_cache "$TMP/repo"
if [ "$(cat "$TMP/cache/yay-bin-13.1.0-1-x86_64.pkg.tar.zst")" = "new-bytes" ] \
    && [ ! -e "$TMP/cache/yay-bin-13.1.0-1-x86_64.pkg.tar.zst.sig" ] \
    && [ "$(cat "$TMP/cache/matugen-bin-4.2.0-1-x86_64.pkg.tar.zst")" = "same" ]; then
    ok "a stale cached package is replaced and a matching one is kept"
else
    err "stale package cache was not repaired"
fi

[ "$FAIL" -eq 0 ]
