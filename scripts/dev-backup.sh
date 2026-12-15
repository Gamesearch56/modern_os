#!/usr/bin/env bash
# Back up what makes this machine a ModernOS development setup, and put
# it back on a fresh install. Everything else comes from the repo.
#
#   dev-backup.sh backup [--out FILE] [--encrypt] [--with-keys] [--wallpapers DIR]
#   dev-backup.sh restore FILE [--yes]
#   dev-backup.sh list FILE
#
# The archive holds:
#   - your settings and secrets from ~/.config/modern (config.json,
#     secrets.json, report-token, battlenet.env, bashrc.local, ...; the
#     links the installer made are left out, they come back with it)
#   - machine-local files in ~/.config/hypr that are not links
#   - a few files from ~/.local/state/modern (install id, launcher
#     history, AI history, tour done, wallpaper)
#   - the working copy of the repo: every branch and commit as a git
#     bundle, plus uncommitted changes and new files (repo/)
#   - with --with-keys: ~/.ssh, ~/.gitconfig and the GitHub CLI login
#   - with --wallpapers DIR: that folder (inside your home)
#
# restore never deletes: a file it replaces is kept next to it as
# NAME.before-restore-<time>. The repo part is used by dev-setup.sh.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/repo-path.sh
source "$SCRIPT_DIR/lib/repo-path.sh"

CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/modern"
STATE_FILES=(install-id launcher-usage.json ai-history.json tour-done current-wallpaper
    theme-last-applied.json theme-image-seeds.json files-place)
# Generated or in use while the desktop runs, or (modern/repo) the
# working copy's path, which dev-setup.sh writes for the new machine.
SKIP_RE='(\.lock|/tokens\.json|\.before-restore-[0-9-]+|/\.config/modern/repo)$'

_TMP=""
_cleanup() { [ -z "$_TMP" ] || rm -rf "$_TMP"; }
say() { printf 'dev-backup: %s\n' "$*"; }

# --no-symkey-cache: gpg-agent would otherwise remember the passphrase,
# and the next open of the archive (even with a wrong one) just worked.
# gpg asks for the passphrase on this terminal (loopback), or reads it
# from MODERN_BACKUP_PASSPHRASE when nothing is there to type into.
run_gpg() {
    if [ -n "${MODERN_BACKUP_PASSPHRASE:-}" ]; then
        gpg --batch --yes --no-symkey-cache --pinentry-mode loopback --passphrase-fd 3 "$@" 3<<<"$MODERN_BACKUP_PASSPHRASE"
    else
        gpg --yes --no-symkey-cache --pinentry-mode loopback "$@" </dev/tty
    fi
}
die() { printf 'dev-backup: %s\n' "$*" >&2; exit 1; }

usage() {
    sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'
    exit 2
}

# Copy a file below $HOME into the staging tree, keeping its mode.
stage_file() {
    local src="$1" stage="$2" rel
    rel="${src#"$HOME"/}"
    [ "$rel" != "$src" ] || return 0
    mkdir -p "$stage/home/$(dirname "$rel")"
    cp -p -- "$src" "$stage/home/$rel"
}

# Regular files below DIR, not following links, not the skipped ones.
stage_tree() {
    local dir="$1" stage="$2" f
    [ -d "$dir" ] || return 0
    while IFS= read -r -d '' f; do
        [[ "$f" =~ $SKIP_RE ]] && continue
        stage_file "$f" "$stage"
    done < <(find "$dir" -type f -print0 2>/dev/null)
}

stage_repo() {
    local repo="$1" stage="$2"
    [ -d "$repo/.git" ] || { say "no git working copy at $repo, skipping the repo"; return 0; }
    mkdir -p "$stage/repo"
    git -C "$repo" bundle create "$stage/repo/repo.bundle" --all >/dev/null 2>&1 \
        || die "could not bundle the repo at $repo"
    git -C "$repo" diff HEAD --binary >"$stage/repo/worktree.patch"
    local list="$stage/repo/untracked.list"
    git -C "$repo" ls-files -z --others --exclude-standard >"$list"
    if [ -s "$list" ]; then
        tar -C "$repo" --null -T "$list" -cf "$stage/repo/untracked.tar"
    fi
    rm -f "$list"
    {
        printf 'dir=%s\n' "${repo#"$HOME"/}"
        printf 'branch=%s\n' "$(git -C "$repo" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
        printf 'head=%s\n' "$(git -C "$repo" rev-parse HEAD 2>/dev/null || true)"
        printf 'origin=%s\n' "$(git -C "$repo" remote get-url origin 2>/dev/null || true)"
    } >"$stage/repo/info"
}

cmd_backup() {
    local out="" encrypt=0 keys=0 walls=""
    while [ $# -gt 0 ]; do
        case "$1" in
            --out) out="${2:-}"; shift 2 ;;
            --encrypt) encrypt=1; shift ;;
            --with-keys) keys=1; shift ;;
            --wallpapers) walls="${2:-}"; shift 2 ;;
            *) usage ;;
        esac
    done
    [ -n "$out" ] || out="$HOME/modernos-backup-$(date +%Y%m%d-%H%M).tar.gz"
    local stage
    stage="$(mktemp -d "${TMPDIR:-/tmp}/modern-backup-XXXXXX")"
    chmod 700 "$stage"
    _TMP="$stage"
    trap '_cleanup' EXIT

    stage_tree "$CONF/modern" "$stage"
    stage_tree "$CONF/hypr" "$stage"
    local f
    for f in "${STATE_FILES[@]}"; do
        [ -f "$STATE/$f" ] && stage_file "$STATE/$f" "$stage"
    done
    if [ "$keys" -eq 1 ]; then
        stage_tree "$HOME/.ssh" "$stage"
        [ -f "$HOME/.gitconfig" ] && stage_file "$HOME/.gitconfig" "$stage"
        stage_tree "$CONF/gh" "$stage"
    fi
    if [ -n "$walls" ]; then
        walls="$(readlink -f "$walls")"
        case "$walls" in
            "$HOME"/*) stage_tree "$walls" "$stage" ;;
            *) die "--wallpapers must be a folder in your home" ;;
        esac
    fi
    stage_repo "$(modern_repo_path)" "$stage"
    printf 'created=%s\nfrom=%s\n' "$(date -Iseconds)" "$(hostname 2>/dev/null || echo unknown)" >"$stage/BACKUP-INFO"

    mkdir -p "$(dirname "$out")"
    (umask 077 && tar -C "$stage" -czf "$out" .)
    if [ "$encrypt" -eq 1 ]; then
        command -v gpg >/dev/null 2>&1 || die "--encrypt needs gpg"
        run_gpg --symmetric --cipher-algo AES256 -o "$out.gpg" "$out" \
            || { rm -f "$out.gpg"; die "encryption failed; the plain archive is $out"; }
        rm -f "$out"
        out="$out.gpg"
    fi
    chmod 600 "$out"
    say "saved $out ($(du -h "$out" | cut -f1))"
    say "it contains passwords and keys: keep it somewhere safe, not in the repo"
}

# Unpack FILE (plain or .gpg) into a new folder and print its path.
unpack() {
    local file="$1" dir
    [ -f "$file" ] || die "no such backup: $file"
    dir="$(mktemp -d "${TMPDIR:-/tmp}/modern-restore-XXXXXX")"
    chmod 700 "$dir"
    case "$file" in
        *.gpg)
            command -v gpg >/dev/null 2>&1 || die "this backup is encrypted; install gnupg"
            run_gpg --decrypt "$file" | tar -C "$dir" -xzf - \
                || die "could not decrypt $file"
            ;;
        *) tar -C "$dir" -xzf "$file" ;;
    esac
    [ -f "$dir/BACKUP-INFO" ] || die "$file is not a ModernOS backup"
    printf '%s\n' "$dir"
}

cmd_list() {
    local dir
    dir="$(unpack "${1:-}")" || exit 1
    _TMP="$dir"
    trap '_cleanup' EXIT
    cat "$dir/BACKUP-INFO"
    [ -f "$dir/repo/info" ] && sed 's/^/repo /' "$dir/repo/info"
    (cd "$dir" && find home -type f | sed 's|^home/|~/|' | sort)
}

cmd_restore() {
    local file="" yes=0
    while [ $# -gt 0 ]; do
        case "$1" in
            --yes) yes=1; shift ;;
            -*) usage ;;
            *) file="$1"; shift ;;
        esac
    done
    [ -n "$file" ] || usage
    local dir
    dir="$(unpack "$file")" || exit 1
    _TMP="$dir"
    trap '_cleanup' EXIT
    if [ "$yes" -ne 1 ]; then
        [ -r /dev/tty ] || die "pass --yes to restore without a question"
        local answer=""
        printf 'Restore the settings and files from %s into %s? Replaced files are kept as .before-restore. [y/N] ' \
            "$(basename "$file")" "$HOME" >/dev/tty
        IFS= read -r answer </dev/tty || true
        case "$answer" in y|Y|yes|j|J|ja) ;; *) die "nothing restored" ;; esac
    fi
    local stamp src rel dest n=0 kept=0
    stamp="$(date +%Y%m%d-%H%M%S)"
    while IFS= read -r -d '' src; do
        rel="${src#"$dir/home/"}"
        dest="$HOME/$rel"
        [ "$rel" = .config/modern/repo ] && continue
        if [ -L "$dest" ]; then
            say "kept the link $dest (the installer owns it)"
            continue
        fi
        if [ -e "$dest" ]; then
            cmp -s "$src" "$dest" && continue
            mv -- "$dest" "$dest.before-restore-$stamp"
            kept=$((kept + 1))
        fi
        mkdir -p "$(dirname "$dest")"
        cp -p -- "$src" "$dest"
        n=$((n + 1))
    done < <(find "$dir/home" -type f -print0 2>/dev/null)
    [ -d "$HOME/.ssh" ] && chmod 700 "$HOME/.ssh"
    say "restored $n files ($kept older ones kept as .before-restore-$stamp)"
}

case "${1:-}" in
    backup) shift; cmd_backup "$@" ;;
    restore) shift; cmd_restore "$@" ;;
    list) shift; cmd_list "$@" ;;
    *) usage ;;
esac
