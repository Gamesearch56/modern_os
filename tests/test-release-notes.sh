#!/usr/bin/env bash
# Keep a Changelog output from a throwaway git repo. No GitHub network.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NOTES="$ROOT/scripts/release-notes.sh"
FAIL=0

err() { printf 'test-release-notes: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-release-notes: ok %s\n' "$*"; }

command -v git >/dev/null 2>&1 || { echo "git required" >&2; exit 1; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/modern-rnotes-XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

protect="${MODERN_PROTECT_HOME:-}"
protect="${protect%/}"
if [ -n "$protect" ]; then
    case "$TMP" in
        "$protect"|"$protect"/*) echo "test-release-notes: refusing protected home" >&2; exit 1 ;;
    esac
fi

git_cfg() {
    git -c core.hooksPath=/dev/null \
        -c user.name='Test' \
        -c user.email='test@example.com' \
        "$@"
}

REPO="$TMP/repo"
mkdir -p "$REPO"
git_cfg -C "$REPO" init -q
git_cfg -C "$REPO" checkout -q -b main
printf 'a\n' >"$REPO/f"
git_cfg -C "$REPO" add f
git_cfg -C "$REPO" commit -q -m "Add the first thing"
git_cfg -C "$REPO" tag -a v0.1.0 -m "v0.1.0"
printf 'b\n' >>"$REPO/f"
git_cfg -C "$REPO" add f
git_cfg -C "$REPO" commit -q -m "Fix the spaced calamares name"
printf 'c\n' >>"$REPO/f"
git_cfg -C "$REPO" add f
git_cfg -C "$REPO" commit -q -m "Write the ISO onto runner disk instead of tmpfs"
git_cfg -C "$REPO" remote add origin git@github.com:Gamesearch56/modern_os.git
git_cfg -C "$REPO" tag -a v0.1.1 -m "v0.1.1"

out="$("$NOTES" --repo "$REPO" v0.1.1)"

expect() {
    local pat="$1" good="$2" bad="$3"
    if printf '%s\n' "$out" | grep -q "$pat"; then
        ok "$good"
    else
        err "$bad"
    fi
}

expect '## \[0.1.1\] - ' "version heading" "missing Keep a Changelog heading"
expect '### Fixed' "Fixed section" "missing Fixed"
expect 'Fix the spaced calamares name' "fix subject" "missing fix subject"
expect 'Write the ISO onto runner disk instead of tmpfs' "instead-of is Fixed" "instead-of not classified Fixed"
if printf '%s\n' "$out" | grep -q 'Add the first thing'; then
    err "v0.1.0 commit leaked into v0.1.1"
else
    ok "range excludes previous tag"
fi
expect 'compare/v0.1.0...v0.1.1' "compare link" "missing compare link"
if printf '%s\n' "$out" | grep -q 'ISO workflow'; then
    err "notes still promise a CI-built ISO"
else
    ok "no ISO footer"
fi

commit() {
    printf '%s\n' "$1" >>"$REPO/f"
    git_cfg -C "$REPO" add f
    git_cfg -C "$REPO" commit -q -m "$1" ${2:+-m "$2"}
}
commit "feat(audio): headset profile switch in the panel (#12)"
commit "fix: lock screen keeps the keyboard layout (#14)"
commit "remove: the old wallpaper picker (#15)"
commit "feat(config)!: settings live in config.json only (#16)"
commit "refactor(bar): one model for all widgets" "BREAKING CHANGE: bar.left ids changed"
commit "feat(launcher): calculator provider (#17)" "Removed: the old calc prefix
  Fixed: indented example lines are not entries"
commit "docs: explain the release flow"
commit "ci: split lint from tests"
out="$("$NOTES" --repo "$REPO" --pr v0.2.0)"
expect '^- \*\*audio:\*\* Headset profile switch in the panel (#12)$' "feat with scope is Added, scope bold" "feat(audio) not rendered"
expect '^### Removed$' "remove: has a Removed section" "missing Removed"
expect '^- The old wallpaper picker (#15)$' "type prefix is stripped" "remove subject kept its prefix"
expect '^### Breaking changes$' "breaking changes section" "missing Breaking changes"
expect 'Settings live in config.json only' "type! is breaking" "feat! not listed"
expect 'One model for all widgets' "BREAKING CHANGE footer is breaking" "footer breaking not listed"
expect '^- The old calc prefix$' "Changelog lines in the body add entries" "body entry missing"
if printf '%s\n' "$out" | grep -q 'indented example'; then
    err "an indented example line became an entry"
else
    ok "only column-0 Changelog lines count"
fi
expect '<summary>Maintenance' "ci/build/test collapse into Maintenance" "missing Maintenance details"
expect '## Release checklist' "--pr adds the release checklist" "missing checklist"
if [ "$(printf '%s\n' "$out" | grep -c 'Settings live in config.json only')" = 1 ]; then
    ok "a breaking change is listed once"
else
    err "breaking change listed twice"
fi
if printf '%s\n' "$out" | awk '/^### Breaking/{b=NR} /^### Added/{a=NR} END{exit !(b && a && b < a)}'; then
    ok "breaking changes come first"
else
    err "Breaking changes are not first"
fi

git_cfg -C "$REPO" tag -a v0.2.0 -m "ModernOS v0.2.0" -m "Headsets switch profiles from the panel."
out="$("$NOTES" --repo "$REPO" v0.2.0)"
expect '^### Highlights$' "tag message body becomes Highlights" "missing Highlights"
expect 'Headsets switch profiles from the panel.' "highlight text" "highlight text missing"
expect '^### Upgrading$' "upgrade note" "missing Upgrading"
if printf '%s\n' "$out" | grep -Fq 'New installations:'; then
    err "the ISO sentence is in the notes before an image is attached"
else
    ok "the ISO sentence waits until the image is attached"
fi
expect 'compare/v0.1.1...v0.2.0' "compare link from the previous tag" "wrong compare range"

# tag-release.yml: a session that may push branches but not tags tags a
# release by pushing release/vX.Y.Z. Its check-and-tag step, run against
# a local "GitHub".
tr="$(mktemp -d)"
python3 - "$ROOT/.github/workflows/tag-release.yml" >"$tr/step.sh" <<'PY'
import sys, yaml
wf = yaml.safe_load(open(sys.argv[1]))
print(next(s["run"] for s in wf["jobs"]["tag"]["steps"] if s.get("id") == "tag"))
PY
git init -q --bare "$tr/origin.git"
git init -q -b main "$tr/w"
( cd "$tr/w"
  git -c user.name=t -c user.email=t@t commit -q --allow-empty -m "base"
  git -c user.name=t -c user.email=t@t commit -q --allow-empty -m "Release v1.2.3 (#9)"
  git remote add origin "$tr/origin.git"
  git push -q origin main )
try_tag() { # name, commit message, extra file?
    ( cd "$tr/w" || exit 1
      git checkout -q --detach origin/main
      [ -z "${3:-}" ] || { echo x >"$3"; git add "$3"; }
      git -c user.name=t -c user.email=t@t commit -q --allow-empty -m "$2"
      GITHUB_OUTPUT="$tr/out" BRANCH="$1" GIT_CONFIG_GLOBAL=/dev/null bash -e "$tr/step.sh" >"$tr/log" 2>&1 )
}
if try_tag release/v1.2.3 $'ModernOS v1.2.3\n\nHighlights here.' \
    && [ "$(git -C "$tr/origin.git" rev-parse 'v1.2.3^{commit}')" = "$(git -C "$tr/origin.git" rev-parse main)" ] \
    && git -C "$tr/origin.git" cat-file -p v1.2.3 | grep -q 'Highlights here.' \
    && grep -qx 'tag=v1.2.3' "$tr/out"; then
    ok "tag-release: an empty commit on the release merge becomes the annotated tag on it"
else
    err "tag-release did not tag: $(cat "$tr/log")"
fi
if ! try_tag release/v1.2.3 $'ModernOS v1.2.3\n\nagain' && grep -q 'exists already' "$tr/log" \
    && ! try_tag release/v1.2.4 $'ModernOS v1.2.4\n\nx' && grep -q "not the 'Release v1.2.4' merge commit" "$tr/log" \
    && ! try_tag release/v1.2.3x $'ModernOS v1.2.3\n' && grep -q 'is not release/vX.Y.Z' "$tr/log"; then
    ok "tag-release refuses a second tag, a commit that is not the release merge, and a bad branch name"
else
    err "tag-release accepted what it should refuse: $(cat "$tr/log")"
fi
git -C "$tr/w" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "Release v1.3.0 (#10)"
git -C "$tr/w" push -q origin HEAD:main
if ! try_tag release/v1.3.0 $'ModernOS v1.3.0\n\nx' sneaky.txt && grep -q 'must not change files' "$tr/log" \
    && ! try_tag release/v1.3.0 $'Something else\n\nx' && grep -q "must start with 'ModernOS v1.3.0'" "$tr/log"; then
    ok "tag-release refuses a commit that changes files or a message without the title"
else
    err "tag-release let a file change or a wrong title through: $(cat "$tr/log")"
fi
rm -rf "$tr"

# release-tested.sh: only a passed VM install test on the PR's last commit
# lets a version be tagged.
rt="$(mktemp -d)"
cat >"$rt/gh" <<'STUB'
#!/usr/bin/env bash
case "$*" in
    *commits/*/pulls*) printf '%s' "$RT_PULLS" | jq -r "${@: -1}" ;;
    *check-runs*) [[ "$*" = *"check_name=VM install test"* ]] || exit 9
        printf '%s' "$RT_RUNS" | jq -r "${@: -1}" ;;
esac
STUB
chmod +x "$rt/gh"
sha="$(printf 'a%.0s' {1..40})"
tested() { PATH="$rt:$PATH" GH_REPO=o/r RT_PULLS="$1" RT_RUNS="$2" "$ROOT/scripts/release-tested.sh" "$sha" >"$rt/out" 2>&1; }
pr='[{"number":7,"merged_at":"x","base":{"ref":"main"},"head":{"sha":"bbb"}}]'
pass='{"check_runs":[{"status":"completed","conclusion":"failure","started_at":"1"},{"status":"completed","conclusion":"success","started_at":"2"}]}'
fail='{"check_runs":[{"status":"completed","conclusion":"success","started_at":"1"},{"status":"completed","conclusion":"failure","started_at":"2"}]}'
if tested "$pr" "$pass" && ! tested "$pr" "$fail" && ! tested "$pr" '{"check_runs":[]}' \
    && ! tested "$pr" '{"check_runs":[{"status":"in_progress","conclusion":null,"started_at":"1"}]}' \
    && ! tested "$pr" '{"check_runs":[{"status":"completed","conclusion":"skipped","started_at":"1"}]}' \
    && ! tested '[]' "$pass"; then
    ok "a version is tagged only after its VM install test passed"
else
    err "release-tested let an untested version through: $(cat "$rt/out")"
fi
rm -rf "${rt:?}"
if python3 - "$ROOT/.github/workflows" <<'PY'
import sys, yaml
d = sys.argv[1]
steps = [s.get("run", "") for s in yaml.safe_load(open(d + "/tag-release.yml"))["jobs"]["tag"]["steps"]]
gate = next(i for i, s in enumerate(steps) if "release-tested.sh" in s)
tag = next(i for i, s in enumerate(steps) if "git tag -a" in s)
name = yaml.safe_load(open(d + "/vm-install.yml"))["jobs"]["vm-install"]["name"]
sys.exit(not (gate < tag and name == "VM install test"))
PY
then
    ok "tag-release asks for the test before it tags"
else
    err "tag-release.yml must run release-tested.sh before tagging, with the job name of vm-install.yml"
fi

[ "$FAIL" -eq 0 ]
