#!/usr/bin/env bash
# iso-release-prune.sh takes the download off every release but one, and
# touches nothing while the release to keep has no image.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP:?}"' EXIT
ok() { printf 'test-iso-release-prune: ok %s\n' "$*"; }
die() { printf 'test-iso-release-prune: FAIL %s\n' "$*" >&2; exit 1; }
# shellcheck source=scripts/lib/iso-release.sh
source "$ROOT/scripts/lib/iso-release.sh"

export REL="$TMP/rel" MODERN_SOURCE_OFFERS="$TMP/offers"
mkdir -p "$TMP/bin"
# A release is a directory: files/ holds the assets, notes the text.
cat >"$TMP/bin/gh" <<'GH'
#!/usr/bin/env bash
set -eu
[ "$1" = release ] || exit 1
case "$2" in
    list) ls "$REL" ;;
    view) case "$*" in
            *assets*) ls "$REL/$3/files" ;;
            *body*) cat "$REL/$3/notes" ;;
          esac ;;
    download) cp "$REL/$3/files/$5" "$7/" ;;
    edit) cp "$5" "$REL/$3/notes" ;;
    delete-asset) rm "$REL/$3/files/$4" ;;
esac
GH
chmod +x "$TMP/bin/gh"
export PATH="$TMP/bin:$PATH"

notes='### Fixed

- a thing

### Upgrading

Installed systems: **Settings → Update** offers this release.

[Full changelog](https://example.org)'
make_release() {
    mkdir -p "$REL/$1/files"
    printf '%s\n' "$notes" | iso_notes_with_download "$(iso_download_block https://example.org "$1" 5 abc KEY)" >"$REL/$1/notes"
    for f in "$ISO_ASSET" SHA256SUMS SHA256SUMS.asc "$1-PACKAGES.txt" "$1-SOURCE-OFFER.txt" extra.txt; do
        echo "$1" >"$REL/$1/files/$f"
    done
}
make_release v1.0.0
make_release v1.0.1
make_release v1.0.2
# As after an edit in the browser.
sed -i 's/$/\r/' "$REL/v1.0.0/notes"
cp -r "$REL" "$TMP/before"

rm "$REL/v1.0.2/files/$ISO_ASSET"
if "$ROOT/scripts/iso-release-prune.sh" v1.0.2 >/dev/null 2>&1; then
    die "it ran although the release to keep has no image"
fi
echo v1.0.2 >"$REL/v1.0.2/files/$ISO_ASSET"
diff -r "$TMP/before" "$REL" || die "something changed although the release to keep has no image"
ok "nothing is removed before the new image is there"

"$ROOT/scripts/iso-release-prune.sh" v1.0.2 --dry-run >/dev/null
diff -r "$TMP/before" "$REL" || die "a dry run changed something"
ok "a dry run changes nothing"

"$ROOT/scripts/iso-release-prune.sh" v1.0.2 >/dev/null
for tag in v1.0.0 v1.0.1; do
    [ "$(ls "$REL/$tag/files")" = extra.txt ] || die "$tag still has: $(ls "$REL/$tag/files")"
    [ "$(cat "$REL/$tag/notes")" = "$notes" ] || die "$tag notes: $(cat "$REL/$tag/notes")"
    [ -s "$TMP/offers/$tag-SOURCE-OFFER.txt" ] && [ -s "$TMP/offers/$tag-PACKAGES.txt" ] \
        || die "the source offer of $tag was not kept"
done
diff -r "$TMP/before/v1.0.2" "$REL/v1.0.2" || die "the kept release changed"
ok "old releases lose download and text, keep their changelog, the newest is untouched"

again="$("$ROOT/scripts/iso-release-prune.sh" v1.0.2)"
grep -q 'v1.0.0: nothing to remove' <<<"$again" || die "a second run is not quiet"
ok "a second run finds nothing"
