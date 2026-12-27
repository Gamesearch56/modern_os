#!/usr/bin/env bash
# Open one pull request per recipe the AUR changed (weekly.yml). Merging it
# is the review: only then does ModernOS build the new recipe. Closing it
# without merging refuses that one version; the next one asks again.
# Needs gh with a token, a clean checkout of dev, and the repository
# setting "Allow GitHub Actions to create and approve pull requests".
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIR="${AUR_REVIEWED_DIR:-$ROOT/install/aur}"
REVIEW="$ROOT/scripts/aur-review.sh"
BASE="${AUR_REVIEW_BASE:-dev}"
log() { printf 'aur-review-pr: %s\n' "$*"; }

cd "$DIR"
# It resets the checkout between two recipes.
[ -z "$(git status --porcelain)" ] || { log "ERROR: uncommitted changes in this checkout"; exit 2; }
start="$(git rev-parse HEAD)"
body="$(mktemp)"
trap 'rm -f "$body"' EXIT
failed=0

open_pr() {
    local name="$1" report="$2" new branch version old number
    new="$(sed -nE '1s/.* -> ([0-9a-f]{12})\)$/\1/p' <<<"$report")"
    [ -n "$new" ] || { log "$name: no commit in the report"; return 1; }
    branch="aur/$name-$new"
    if [ -n "$(gh pr list --state all --head "$branch" --json number -q '.[].number')" ]; then
        log "$name: $new was already proposed"
        return 0
    fi
    git switch -q -C "$branch" "$start"
    "$REVIEW" accept "$name" || return 1
    # The AUR moved between the two looks: the next run proposes that one.
    [ "$(cut -c1-12 "$name/REVIEWED")" = "$new" ] || { log "$name changed again meanwhile"; return 1; }
    version="$(sed -nE 's/^\tpkgver = //p' "$name/.SRCINFO" | head -n 1)"
    git add -- "$name"
    git commit -q -m "build(aur): review $name $version"
    git push -q --force origin "HEAD:refs/heads/$branch"
    {
        printf 'The AUR changed the recipe of %s. **Read the changed files before merging:** ' "$name"
        printf 'merging is what lets ModernOS build it.\n\n'
        printf -- '- New sources should come from the same project as before.\n'
        printf -- '- Nothing in it should download or run anything else.\n'
        printf -- '- Close this without merging to refuse this version.\n\n'
        printf 'https://aur.archlinux.org/cgit/aur.git/log/?h=%s\n\n' "$name"
        # Written by strangers: no fence and no mention may get out of it.
        printf '~~~~text\n'
        grep -E '^  (20[0-9]{2}-|WARNING)' <<<"$report" | tr -d '~`' | cut -c1-200 | head -n 40 || true
        printf '~~~~\n'
    } >"$body"
    gh pr create --base "$BASE" --head "$branch" --title "build(aur): review $name $version" \
        --body-file "$body" || return 1
    while read -r number old; do
        case "$old" in
            "$branch") ;;
            "aur/$name-"????????????) gh pr close "$number" --comment "Replaced by a newer version of the recipe." || true ;;
        esac
    done < <(gh pr list --state open --json number,headRefName -q '.[] | "\(.number) \(.headRefName)"')
}

for dir in "$DIR"/*/; do
    name="$(basename "$dir")"
    rc=0
    report="$("$REVIEW" check "$name")" || rc=$?
    case "$rc" in
        0) log "$name is unchanged" ;;
        1) open_pr "$name" "$report" || { log "ERROR: no pull request for $name"; failed=1; } ;;
        *) failed=1 ;;
    esac
    git reset -q --hard
    git switch -q --detach "$start"
done
exit "$failed"
