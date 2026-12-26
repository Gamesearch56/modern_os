#!/usr/bin/env bash
# Did the VM install test pass for this release commit? Exits 0 only when
# the pull request that brought the commit to main has a successful
# "VM install test" on its last commit. tag-release.yml asks before it tags.
# Usage: release-tested.sh COMMIT    (needs gh; GH_REPO or the clone's repo)
set -euo pipefail

CHECK="VM install test"
commit="${1:-}"
die() { printf 'release-tested: %s\n' "$*" >&2; exit 1; }

[[ "$commit" =~ ^[0-9a-f]{40}$ ]] || die "usage: release-tested.sh COMMIT (full hash)"
repo="${GH_REPO:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"

read -r number head < <(gh api "repos/$repo/commits/$commit/pulls" \
    --jq '[.[] | select(.merged_at != null and .base.ref == "main")][0] | select(. != null) | "\(.number) \(.head.sha)"') || true
[ -n "${head:-}" ] || die "$commit came to main without a pull request, so it was never tested"

result="$(gh api -X GET "repos/$repo/commits/$head/check-runs" -f check_name="$CHECK" -f filter=latest \
    --jq '[.check_runs[]] | sort_by(.started_at) | last | if . == null then "missing" elif .status != "completed" then .status else .conclusion end')"
[ "$result" = success ] || die "'$CHECK' of PR #$number is '$result', not 'success'; fix it and merge again, or run the job again"
printf 'release-tested: PR #%s installed and booted in the VM\n' "$number"
