#!/usr/bin/env bash
# A development machine moves to a fresh install: dev-backup.sh packs the
# settings, secrets and working copy (unpushed commits, branches,
# uncommitted changes, new files); dev-setup.sh --from rebuilds it on a
# new home without touching the installer's links. All in temp homes,
# with a local "GitHub" and a stub installer.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAIL=0
err() { printf 'test-dev-setup: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-dev-setup: ok %s\n' "$*"; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/modern-devsetup-test-XXXXXX")"
# gpg-agent starts per GNUPGHOME; stop the test's ones with it.
cleanup() {
    local h
    for h in "$TMP/gnupg-main" "$TMP/gnupg"; do
        [ -d "$h" ] && GNUPGHOME="$h" gpgconf --kill all >/dev/null 2>&1 || true
    done
    [ -n "${KEEP:-}" ] || rm -rf "$TMP"
}
trap cleanup EXIT
# Nothing from the machine running it: a push hook, a terminal or a
# desktop app can hand git config and repository paths down in the
# environment (GIT_CONFIG_COUNT, GIT_DIR, …), and gpg-agent can remember
# passphrases. The fixtures get their own git config and gpg home.
while IFS= read -r v; do unset "$v"; done < <(compgen -e | grep -E '^GIT_' || true)
export GNUPGHOME="$TMP/gnupg-main"
mkdir -m 700 "$GNUPGHOME"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export GIT_CONFIG_GLOBAL="$TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global init.defaultBranch main
git config --global protocol.file.allow always

# "GitHub": a bare repo with main and dev.
seed="$TMP/seed"
git init -q "$seed"
mkdir -p "$seed/install" "$seed/.githooks" "$seed/scripts"
printf 'hello\n' >"$seed/README.md"
printf '#!/bin/sh\nexit 0\n' >"$seed/.githooks/pre-commit"
cp "$ROOT/scripts/dev-backup.sh" "$seed/scripts/"
mkdir -p "$seed/scripts/lib"
cp "$ROOT/scripts/lib/repo-path.sh" "$seed/scripts/lib/"
printf '#!/bin/sh\nexit 0\n' >"$seed/install/install.sh"
chmod +x "$seed/install/install.sh" "$seed/.githooks/pre-commit" "$seed/scripts/dev-backup.sh"
git -C "$seed" add -A && git -C "$seed" commit -qm base
git -C "$seed" branch dev
github="$TMP/github.git"
git clone -q --bare "$seed" "$github"

# The old PC: a working copy with work GitHub has not seen.
OLD="$TMP/old"
mkdir -p "$OLD/.config/modern" "$OLD/.config/hypr" "$OLD/.local/state/modern" "$OLD/Wallpaper"
work="$OLD/CursorProjects/modern_dotfile"
git clone -q --branch dev "$github" "$work"
printf 'unpushed\n' >"$work/feature.txt"
git -C "$work" add feature.txt && git -C "$work" commit -qm "local work"
git -C "$work" branch feat/idea
printf 'hello, edited\n' >"$work/README.md"
printf 'draft\n' >"$work/notes-new.txt"
printf '%s\n' "$work" >"$OLD/.config/modern/repo"
printf '{"gaming":{"hdrSession":true}}\n' >"$OLD/.config/modern/config.json"
printf '{"token":"abc"}\n' >"$OLD/.config/modern/secrets.json"
printf 'generated\n' >"$OLD/.config/modern/tokens.json"
: >"$OLD/.config/modern/config.json.lock"
ln -s "$work/README.md" "$OLD/.config/modern/config.default.json"
printf 'idle old\n' >"$OLD/.config/hypr/hypridle.conf"
ln -s "$work/README.md" "$OLD/.config/hypr/hyprland.lua"
printf '11111111-1111-4111-8111-111111111111\n' >"$OLD/.local/state/modern/install-id"
printf 'log\n' >"$OLD/.local/state/modern/quickshell.log"
printf 'img\n' >"$OLD/Wallpaper/mine.jpg"

archive="$TMP/backup.tar.gz"
HOME="$OLD" XDG_CONFIG_HOME="$OLD/.config" XDG_STATE_HOME="$OLD/.local/state" \
    "$ROOT/scripts/dev-backup.sh" backup --out "$archive" --wallpapers "$OLD/Wallpaper" >/dev/null
listing="$(HOME="$OLD" "$ROOT/scripts/dev-backup.sh" list "$archive")"
# shellcheck disable=SC2088 # the listing prints ~/ literally
if [ "$(stat -c %a "$archive")" = 600 ] \
    && grep -qx '~/.config/modern/config.json' <<<"$listing" \
    && grep -qx '~/.config/modern/secrets.json' <<<"$listing" \
    && grep -qx '~/.config/hypr/hypridle.conf' <<<"$listing" \
    && grep -qx '~/.local/state/modern/install-id' <<<"$listing" \
    && grep -qx '~/Wallpaper/mine.jpg' <<<"$listing" \
    && ! grep -q 'tokens.json\|config.json.lock\|config.default.json\|hyprland.lua\|quickshell.log' <<<"$listing" \
    && grep -q '^repo branch=dev$' <<<"$listing"; then
    ok "backup: settings, secrets, state, wallpapers and the repo; no links, logs or generated files; private"
else
    err "backup contents: $listing"
fi

# The new PC: a fresh install with its own settings and installer links.
NEW="$TMP/new"
mkdir -p "$NEW/.config/modern" "$NEW/.config/hypr"
git clone -q "$github" "$NEW/modern_os"
printf '{"fresh":true}\n' >"$NEW/.config/modern/config.json"
printf 'idle fresh\n' >"$NEW/.config/hypr/hypridle.conf"
ln -s "$NEW/modern_os/README.md" "$NEW/.config/hypr/hyprland.lua"
cat >"$TMP/installer" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >"$TMP/installer.args"
EOF
chmod +x "$TMP/installer"

HOME="$NEW" XDG_CONFIG_HOME="$NEW/.config" XDG_STATE_HOME="$NEW/.local/state" MODERN_DEV_INSTALLER="$TMP/installer" \
    "$ROOT/scripts/dev-setup.sh" --from "$archive" --yes >"$TMP/setup.log" 2>&1 || err "dev-setup failed: $(cat "$TMP/setup.log")"
nw="$NEW/CursorProjects/modern_dotfile"
if [ "$(git -C "$nw" rev-parse --abbrev-ref HEAD 2>/dev/null)" = dev ] \
    && [ -f "$nw/feature.txt" ] \
    && git -C "$nw" show-ref -q --verify refs/heads/feat/idea \
    && [ "$(cat "$nw/README.md")" = "hello, edited" ] \
    && [ "$(cat "$nw/notes-new.txt")" = draft ] \
    && [ "$(git -C "$nw" remote get-url origin)" = "$github" ]; then
    ok "working copy: unpushed commit, every branch, uncommitted change, new file, origin on GitHub"
else
    err "working copy not rebuilt: branch=$(git -C "$nw" rev-parse --abbrev-ref HEAD 2>&1) \
feature=$([ -f "$nw/feature.txt" ] && echo yes || echo no) \
feat/idea=$(git -C "$nw" show-ref -q --verify refs/heads/feat/idea && echo yes || echo no) \
README=$(cat "$nw/README.md" 2>&1) notes=$(cat "$nw/notes-new.txt" 2>&1) \
origin=$(git -C "$nw" remote get-url origin 2>&1) want=$github git=$(git --version)
$(cat "$TMP/setup.log")"
fi
if [ "$(cat "$NEW/.config/modern/repo")" = "$nw" ] && [ -x "$nw/.git/hooks/pre-commit" ] \
    && [ "$(cat "$TMP/installer.args")" = "--dotfiles-only --yes --target $NEW" ]; then
    ok "the desktop runs from it: repo pointer, git hooks, dotfiles relinked"
else
    err "pointer/hooks/installer: $(cat "$TMP/installer.args" 2>/dev/null)"
fi
if grep -q hdrSession "$NEW/.config/modern/config.json" \
    && grep -q fresh "$NEW"/.config/modern/config.json.before-restore-* \
    && [ "$(cat "$NEW/.config/hypr/hypridle.conf")" = "idle old" ] \
    && [ -L "$NEW/.config/hypr/hyprland.lua" ] \
    && [ "$(readlink "$NEW/.config/hypr/hyprland.lua")" = "$NEW/modern_os/README.md" ] \
    && [ -f "$NEW/Wallpaper/mine.jpg" ] && [ -f "$NEW/.config/modern/secrets.json" ]; then
    ok "settings and secrets back; the fresh ones kept as .before-restore; installer links untouched"
else
    err "restore: $(ls -la "$NEW/.config/modern")"
fi

# No backup: a plain clone of the branch.
FRESH="$TMP/fresh"
mkdir -p "$FRESH"
HOME="$FRESH" XDG_CONFIG_HOME="$FRESH/.config" MODERN_DEV_INSTALLER="$TMP/installer" \
    "$ROOT/scripts/dev-setup.sh" --url "$github" --yes >/dev/null 2>&1 || err "fresh dev-setup failed"
if [ "$(git -C "$FRESH/CursorProjects/modern_dotfile" rev-parse --abbrev-ref HEAD 2>/dev/null)" = dev ] \
    && [ "$(cat "$FRESH/.config/modern/repo")" = "$FRESH/CursorProjects/modern_dotfile" ]; then
    ok "without a backup it clones dev from GitHub"
else
    err "fresh clone path"
fi

# Encrypted: one passphrase, the same result.
if command -v gpg >/dev/null 2>&1; then
    export GNUPGHOME="$TMP/gnupg"
    mkdir -m 700 "$GNUPGHOME"
    enc="$TMP/enc.tar.gz"
    HOME="$OLD" XDG_CONFIG_HOME="$OLD/.config" XDG_STATE_HOME="$OLD/.local/state" MODERN_BACKUP_PASSPHRASE=pw \
        "$ROOT/scripts/dev-backup.sh" backup --out "$enc" --encrypt >/dev/null 2>&1 || err "encrypted backup failed"
    ENC="$TMP/enchome"
    mkdir -p "$ENC/.config/modern"
    HOME="$ENC" XDG_CONFIG_HOME="$ENC/.config" XDG_STATE_HOME="$ENC/.local/state" MODERN_DEV_INSTALLER="$TMP/installer" \
        MODERN_BACKUP_PASSPHRASE=pw "$ROOT/scripts/dev-setup.sh" --from "$enc.gpg" --yes >"$TMP/enc.log" 2>&1 || err "encrypted dev-setup: $(cat "$TMP/enc.log")"
    if [ ! -e "$enc" ] && [ -f "$enc.gpg" ] && ! tar -tzf "$enc.gpg" >/dev/null 2>&1 \
        && [ -f "$ENC/CursorProjects/modern_dotfile/feature.txt" ] && grep -q hdrSession "$ENC/.config/modern/config.json" \
        && ! HOME="$ENC" MODERN_BACKUP_PASSPHRASE=wrong "$ROOT/scripts/dev-backup.sh" list "$enc.gpg" >/dev/null 2>&1; then
        ok "encrypted backup: only the .gpg is left, it opens with the passphrase and not without"
    else
        err "encrypted round trip: plain-left=$([ -e "$enc" ] && echo yes || echo no) \
gpg-file=$([ -f "$enc.gpg" ] && echo yes || echo no) \
feature=$([ -f "$ENC/CursorProjects/modern_dotfile/feature.txt" ] && echo yes || echo no) \
wrong-passphrase-opens=$(HOME="$ENC" MODERN_BACKUP_PASSPHRASE=wrong "$ROOT/scripts/dev-backup.sh" list "$enc.gpg" >/dev/null 2>&1 && echo yes || echo no) \
$(gpg --version | head -n 1)
$(cat "$TMP/enc.log")"
    fi
fi

# Asks first; without a terminal and without --yes it changes nothing.
if ! HOME="$TMP/none" setsid -w "$ROOT/scripts/dev-setup.sh" --url "$github" </dev/null >/dev/null 2>&1 \
    && [ ! -e "$TMP/none" ] \
    && ! HOME="$NEW" setsid -w "$ROOT/scripts/dev-backup.sh" restore "$archive" </dev/null >/dev/null 2>&1; then
    ok "both ask before changing anything"
else
    err "ran without confirmation"
fi

[ "$FAIL" -eq 0 ] || exit 1
printf 'test-dev-setup: ok\n'
