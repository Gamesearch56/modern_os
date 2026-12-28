#!/usr/bin/env bash
# pam_exec (expose_authtok, seteuid) on greetd auth. stdin is the password
# just typed. A login keyring that does not open with that password makes
# gnome-keyring ask to create "Default Keyring"; an empty one then makes
# Vivaldi refuse its secret store. Drop the stale file so pam_gnome_keyring
# creates a new login keyring with this password, and make it the default.
#
# Exit 0 tells greetd.pam to skip pam_gnome_keyring: a keyring with
# modern-open.key beside it has that key as its password, the session opens
# it (scripts/keyring-open.py), and it must not be dropped here. Everything
# else exits 1, so a script that fails still leaves the usual unlock.
set -euo pipefail
umask 077

password=""
IFS= read -r password || true

home="${MODERN_KEYRING_HOME:-}"
if [ -z "$home" ]; then
    user="${PAM_USER:-}"
    [ -n "$user" ] || exit 1
    home="$(getent passwd -- "$user" 2>/dev/null | cut -d: -f6 || true)"
fi
[ -n "$home" ] || exit 1

dir="$home/.local/share/keyrings"
mkdir -p "$dir"
chmod 0700 "$dir" || true

login="$dir/login.keyring"
result=1
if [ -e "$dir/modern-open.key" ] || [ -e "$dir/modern-open.key.new" ]; then
    result=0
fi
checker="$(cd "$(dirname "$0")" && pwd)/keyring-match.py"
if [ "$result" -eq 1 ] && [ -f "$login" ] && [ -f "$checker" ]; then
    status=0
    printf '%s' "$password" | /usr/bin/python3 "$checker" "$login" || status=$?
    if [ "$status" -eq 1 ]; then
        rm -f -- "$login"
    fi
fi

printf 'login\n' >"$dir/default"
chmod 0600 "$dir/default" || true
password=""

# pam_exec runs this as root. A keyrings directory it created, or one an
# older version left root-owned, shuts the user's own keyring daemon out
# ("couldn't create temporary file ... permission denied").
if [ "$(id -u)" -eq 0 ]; then
    owner="$(stat -c '%u:%g' -- "$home" 2>/dev/null || true)"
    if [ -n "$owner" ]; then
        chown -- "$owner" "$home/.local" "$home/.local/share" 2>/dev/null || true
        chown -R -- "$owner" "$dir" 2>/dev/null || true
    fi
fi
exit "$result"
