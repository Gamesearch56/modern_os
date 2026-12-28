#!/usr/bin/env bash
# pam_exec (expose_authtok, seteuid) on greetd auth. stdin is the password
# just typed. A login keyring that does not open with that password makes
# gnome-keyring ask to create "Default Keyring"; an empty one then makes
# Vivaldi refuse its secret store. Drop the stale file so pam_gnome_keyring
# creates a new login keyring with this password, and make it the default.
#
# Exit 0 tells greetd.pam to skip pam_gnome_keyring: with automatic login
# on, a keyring without a password has to stay that way. Unlocking it with
# the typed one would give it that password, and the next automatic login
# would ask for it (scripts/keyring-open.py). Everything else exits 1, so
# a script that fails still leaves the usual unlock.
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
autologin_user() {
    awk -F'"' '/^\[/ { on = ($0 == "[initial_session]") } on && /^user *=/ { print $2; exit }' \
        "${MODERN_KEYRING_GREETD:-/etc/greetd/config.toml}" 2>/dev/null
}
# A keyring without a password is a text file.
if [ -f "$login" ] && [ "$(head -c 9 -- "$login" | tr -d '\0')" = "[keyring]" ] \
    && [ "$(autologin_user)" = "${PAM_USER:-}" ] && [ -n "${PAM_USER:-}" ]; then
    result=0
fi
checker="$(cd "$(dirname "$0")" && pwd)/keyring-match.py"
if [ -f "$login" ] && [ -f "$checker" ]; then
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
