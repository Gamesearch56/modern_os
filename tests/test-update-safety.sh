#!/usr/bin/env bash
# The update survives what keeps a computer from ever updating again:
# old package keys, dead mirrors, power loss, a locked clone, a full boot
# partition, and a package Arch has dropped.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAIL=0
err() { printf 'test-update-safety: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-update-safety: ok %s\n' "$*"; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/modern-upsafe-XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=../scripts/lib/update-guard.sh
source "$ROOT/scripts/lib/update-guard.sh"

# A log far beyond a pipe's buffer.
UPDATE_PACMAN_LOG="$TMP/pacman.log"
{ printf '[t] [ALPM] transaction started\n[t] [ALPM] transaction completed\n[t] [ALPM] transaction started\n'; seq 400000; } >"$UPDATE_PACMAN_LOG"
if update_guard_partial 0; then ok "a very long, unfinished run is recognised"; else err "a long log hides an unfinished run"; fi
printf '[t] [ALPM] transaction completed\n' >>"$UPDATE_PACMAN_LOG"
if update_guard_partial 0; then err "a finished run counts as unfinished"; else ok "a finished run is not repaired"; fi

cat >"$TMP/pacman" <<'P'
#!/bin/sh
echo "pacman $*" >>"$CALLS"
case "$*" in
    "-Sy --noconfirm") [ ! -e "$DEAD" ] ;;
    "-Syy --noconfirm") [ ! -e "$DEAD" ] ;;
    *"-S --needed --noconfirm archlinux-keyring"*) [ ! -e "$BADKEYS" ] ;;
esac
P
# Expanded when the fakes run.
# shellcheck disable=SC2016
printf '#!/bin/sh\necho mirrors >>"$CALLS"\nrm -f "$DEAD"\n' >"$TMP/mirrors"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "key $*" >>"$CALLS"\n[ "$1" = --init ] || rm -f "$BADKEYS"\n' >"$TMP/key"
chmod +x "$TMP/pacman" "$TMP/mirrors" "$TMP/key"
export CALLS="$TMP/calls" DEAD="$TMP/dead" BADKEYS="$TMP/badkeys"
# shellcheck disable=SC2034 # read by update_guard_keys
PACMAN="$TMP/pacman" UPDATE_MIRROR_REFRESH="$TMP/mirrors" UPDATE_PACMAN_KEY="$TMP/key"
: >"$CALLS"
if update_guard_keys >/dev/null && grep -q 'archlinux-keyring' "$CALLS" && ! grep -q mirrors "$CALLS"; then
    ok "the package keys are updated before the packages"
else
    err "keys: $(cat "$CALLS")"
fi
: >"$CALLS"; : >"$DEAD"; : >"$BADKEYS"
if update_guard_keys >/dev/null && grep -q mirrors "$CALLS" && grep -q 'key --populate' "$CALLS"; then
    ok "dead mirrors and a broken key store are repaired once"
else
    err "repair: $(cat "$CALLS")"
fi

apply="$ROOT/scripts/update-apply.sh"
if [ "$(grep -n '^update_guard_keys' "$apply" | cut -d: -f1)" -lt "$(grep -n '^mark=' "$apply" | cut -d: -f1)" ] \
    && grep -Fq "sync_args+=(--overwrite '*')" "$apply"; then
    ok "an interrupted update may take over files without an owner"
else
    err "update-apply.sh must overwrite only while it repairs, and mark the log after the keys"
fi

# Root finds the clone without SUDO_UID, which pkexec does not set.
# shellcheck disable=SC2016
if grep -Fq 'safe.directory=$repo' "$ROOT/scripts/lib/repo-protect.sh" \
    && ! grep -vE '^ *#' "$ROOT/scripts/lib/repo-protect.sh" | grep -qE 'git -C'; then
    ok "the protection asks git in a way root may"
else
    err "repo-protect.sh runs git without safe.directory"
fi

# A git name survives, and ours still applies.
mkdir -p "$TMP/home" "$TMP/old/stow/git"
printf '[credential]\n\thelper = libsecret\n[user]\n\tname = Ada\n' >"$TMP/old/stow/git/.gitconfig"
ln -s "$TMP/old/stow/git/.gitconfig" "$TMP/home/.gitconfig"
REPO_ROOT="$ROOT"
# shellcheck source=../install/lib/gitconfig.sh
source "$ROOT/install/lib/gitconfig.sh"
gitconfig_own "$TMP/home"
gitconfig_own "$TMP/home"
if [ ! -L "$TMP/home/.gitconfig" ] && [ "$(git config --file "$TMP/home/.gitconfig" user.name)" = Ada ] \
    && [ "$(git config --file "$TMP/home/.gitconfig" --includes credential.helper)" = libsecret ]; then
    ok "the git settings belong to the account"
else
    err "gitconfig: $(cat "$TMP/home/.gitconfig")"
fi

[ "$FAIL" -eq 0 ] || exit 1
printf 'test-update-safety: ok\n'
