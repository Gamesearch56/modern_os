#!/usr/bin/env bash
# Turn a fresh ModernOS install into a development machine: a working
# copy of the repo that the desktop runs from, with the git hooks on.
#
#   dev-setup.sh [--from BACKUP] [--dir DIR] [--branch BRANCH] [--url URL] [--yes]
#
#   --from    a dev-backup.sh archive: the working copy comes from it
#             (every branch, commit, uncommitted change and new file),
#             and the settings and secrets in it are restored at the end
#   --dir     where the working copy goes (default ~/CursorProjects/modern_dotfile)
#   --branch  the branch to work on when cloning fresh (default dev)
#   --url     the GitHub repo (default: the installed clone's origin)
#
# Steps: get the working copy, point ~/.config/modern/repo at it, install
# the git hooks, link the dotfiles from it (install.sh --dotfiles-only;
# links it replaces are moved to a backup folder, nothing is deleted),
# then restore the backup. An existing working copy is used as it is.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
DIR="$HOME/CursorProjects/modern_dotfile"
BRANCH="dev"
URL=""
FROM=""
YES=0

say() { printf 'dev-setup: %s\n' "$*"; }
die() { printf 'dev-setup: %s\n' "$*" >&2; exit 1; }

while [ $# -gt 0 ]; do
    case "$1" in
        --from) FROM="${2:-}"; shift 2 ;;
        --dir) DIR="${2:-}"; shift 2 ;;
        --branch) BRANCH="${2:-}"; shift 2 ;;
        --url) URL="${2:-}"; shift 2 ;;
        --yes) YES=1; shift ;;
        -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) die "unknown option $1 (see --help)" ;;
    esac
done
case "$DIR" in /*) ;; *) DIR="$PWD/$DIR" ;; esac
[ -z "$FROM" ] || FROM="$(readlink -f "$FROM")"

if [ -z "$URL" ]; then
    URL="$(git -C "$HOME/modern_os" remote get-url origin 2>/dev/null || true)"
    [ -n "$URL" ] || URL="https://github.com/Gamesearch56/modern_os.git"
fi

if [ "$YES" -ne 1 ]; then
    [ -r /dev/tty ] || die "pass --yes to run without a question"
    printf 'Set up ModernOS development in %s%s? [y/N] ' "$DIR" "${FROM:+ from $(basename "$FROM")}" >/dev/tty
    answer=""
    IFS= read -r answer </dev/tty || true
    case "$answer" in y|Y|yes|j|J|ja) ;; *) die "nothing changed" ;; esac
fi

# The repo part of a backup, unpacked once.
work=""
cleanup() { [ -z "$work" ] || rm -rf "$work"; }
trap cleanup EXIT
if [ -n "$FROM" ]; then
    [ -f "$FROM" ] || die "no such backup: $FROM"
    work="$(mktemp -d "${TMPDIR:-/tmp}/modern-devsetup-XXXXXX")"
    # An encrypted backup is opened once; the restore below reuses it.
    case "$FROM" in
        *.gpg)
            plain="$work/backup.tar.gz"
            if [ -n "${MODERN_BACKUP_PASSPHRASE:-}" ]; then
                (umask 077 && gpg --batch --yes --no-symkey-cache --pinentry-mode loopback --passphrase-fd 3 \
                    -o "$plain" --decrypt "$FROM" 3<<<"$MODERN_BACKUP_PASSPHRASE")
            else
                (umask 077 && gpg --yes --no-symkey-cache --pinentry-mode loopback -o "$plain" --decrypt "$FROM" </dev/tty)
            fi || die "could not decrypt $FROM"
            FROM="$plain"
            ;;
    esac
    tar -C "$work" -xzf "$FROM" ./repo 2>/dev/null || true
fi
bundle="${work:+$work/repo/repo.bundle}"

# 1. The working copy.
if [ -d "$DIR/.git" ]; then
    say "using the working copy that is already in $DIR"
elif [ -n "$bundle" ] && [ -f "$bundle" ]; then
    say "restoring the working copy from the backup into $DIR"
    mkdir -p "$(dirname "$DIR")"
    git clone -q "$bundle" "$DIR"
    branch="$(sed -n 's/^branch=//p' "$work/repo/info" 2>/dev/null || true)"
    # Every branch the backup had, not only the one it was on.
    while IFS= read -r ref; do
        name="${ref#refs/remotes/origin/}"
        [ "$name" = HEAD ] && continue
        git -C "$DIR" show-ref -q --verify "refs/heads/$name" \
            || git -C "$DIR" branch -q "$name" "origin/$name"
    done < <(git -C "$DIR" for-each-ref --format='%(refname)' refs/remotes/origin)
    if [ -n "$branch" ] && [ "$branch" != HEAD ]; then
        git -C "$DIR" checkout -q "$branch"
    fi
    git -C "$DIR" remote set-url origin "$URL"
    git -C "$DIR" fetch -q origin 2>/dev/null \
        || say "could not reach $URL now; 'git fetch' later picks up what GitHub has"
    if [ -s "$work/repo/worktree.patch" ]; then
        if git -C "$DIR" apply --whitespace=nowarn "$work/repo/worktree.patch"; then
            say "put back the uncommitted changes"
        else
            say "the uncommitted changes did not apply; they are in the backup (repo/worktree.patch)"
        fi
    fi
    if [ -f "$work/repo/untracked.tar" ]; then
        tar -C "$DIR" -xf "$work/repo/untracked.tar" --skip-old-files
        say "put back the new files that were not committed"
    fi
else
    say "cloning $URL ($BRANCH) into $DIR"
    mkdir -p "$(dirname "$DIR")"
    git clone -q --branch "$BRANCH" "$URL" "$DIR"
fi

# 2. The desktop runs from this copy (scripts/lib/repo-path.sh).
mkdir -p "$CONF/modern"
printf '%s\n' "$DIR" >"$CONF/modern/repo"
say "$CONF/modern/repo points at $DIR"

# 3. Lint before a commit, the whole suite before a push.
if [ -d "$DIR/.githooks" ]; then
    mkdir -p "$DIR/.git/hooks"
    cp "$DIR"/.githooks/* "$DIR/.git/hooks/"
    chmod +x "$DIR"/.git/hooks/*
    say "git hooks installed"
fi

# 4. The dotfiles link into the working copy instead of ~/modern_os.
installer="${MODERN_DEV_INSTALLER:-$DIR/install/install.sh}"
[ -x "$installer" ] || die "no installer at $installer"
say "linking the dotfiles from $DIR (this can take a minute)"
"$installer" --dotfiles-only --yes --target "$HOME"

# 5. Settings, secrets and keys from the backup, over the fresh ones.
if [ -n "$FROM" ]; then
    restore="${MODERN_DEV_BACKUP:-$DIR/scripts/dev-backup.sh}"
    [ -x "$restore" ] || restore="$SCRIPT_DIR/dev-backup.sh"
    "$restore" restore "$FROM" --yes
fi

say "done. Log out and back in once, so Hyprland and the shell start from $DIR"
