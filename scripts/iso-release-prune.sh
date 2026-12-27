#!/usr/bin/env bash
# Leaves the ISO download on one release only: every other release loses
# its image, checksums, signature, package list and source offer, and the
# Download section in its notes. The releases, tags and changelogs stay.
# Usage: iso-release-prune.sh vX.Y.Z [--dry-run]    (the release to keep)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/lib/iso-release.sh
source "$ROOT/scripts/lib/iso-release.sh"

# The source offer promises the exact package versions for three years to
# everyone who has the old image, so both lists are kept here.
KEEP_DIR="${MODERN_SOURCE_OFFERS:-${XDG_DATA_HOME:-$HOME/.local/share}/modern/source-offers}"
KEEP=""
DRY=0

log() { printf 'iso-release-prune: %s\n' "$*"; }
die() { printf 'iso-release-prune: ERROR: %s\n' "$*" >&2; exit 1; }

for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY=1 ;;
        v*) KEEP="$arg" ;;
        *) die "usage: iso-release-prune.sh vX.Y.Z [--dry-run]" ;;
    esac
done
[[ "$KEEP" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "name the release to keep (vX.Y.Z)"
command -v gh >/dev/null 2>&1 || die "gh is missing"
cd "$ROOT"

assets_of() { gh release view "$1" --json assets --jq '.assets[].name'; }

names="$(assets_of "$KEEP")" || die "no release $KEEP"
grep -qxF "$ISO_ASSET" <<<"$names" || die "$KEEP has no image yet; nothing was removed"

work="$(mktemp -d)"
trap 'rm -rf "${work:?}"' EXIT
gh release list --limit 1000 --json tagName --jq '.[].tagName' >"$work/tags"

while IFS= read -r tag <&3; do
    [ -n "$tag" ] && [ "$tag" != "$KEEP" ] || continue
    names="$(assets_of "$tag")"
    gone=()
    for name in "$ISO_ASSET" SHA256SUMS SHA256SUMS.asc "$tag-PACKAGES.txt" "$tag-SOURCE-OFFER.txt"; do
        grep -qxF "$name" <<<"$names" && gone+=( "$name" )
    done
    gh release view "$tag" --json body --jq .body | tr -d '\r' >"$work/old"
    iso_notes_without_download <"$work/old" >"$work/new"
    notes=0
    if grep -qxF -e "$ISO_NOTES_START" -e "$ISO_INSTALL_LINE" "$work/old"; then
        notes=1
    fi
    if [ "${#gone[@]}" -eq 0 ] && [ "$notes" -eq 0 ]; then
        log "$tag: nothing to remove"
        continue
    fi
    if [ "$DRY" -eq 1 ]; then
        log "$tag: would remove ${gone[*]:-no files}$([ "$notes" -eq 0 ] || echo ' and the download text')"
        continue
    fi
    for name in "${gone[@]}"; do
        case "$name" in
            *-PACKAGES.txt|*-SOURCE-OFFER.txt)
                mkdir -p "$KEEP_DIR"
                gh release download "$tag" --pattern "$name" --dir "$KEEP_DIR" --clobber
                [ -s "$KEEP_DIR/$name" ] || die "$tag: $name was not saved, stopped before removing it"
                ;;
        esac
    done
    [ "$notes" -eq 0 ] || gh release edit "$tag" --notes-file "$work/new" >/dev/null
    for name in "${gone[@]}"; do
        gh release delete-asset "$tag" "$name" --yes
    done
    log "$tag: removed ${gone[*]:-no files}$([ "$notes" -eq 0 ] || echo ' and the download text')"
done 3<"$work/tags"

if [ "$DRY" -eq 1 ]; then
    log "dry run, nothing was changed"
else
    log "done: only $KEEP offers a download; package lists and source offers are in $KEEP_DIR"
fi
