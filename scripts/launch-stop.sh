#!/usr/bin/env bash
# Stop a program that is taking too long to open (the X on the shell's
# "taking longer than usual" pill).
#
# Usage: launch-stop.sh [--dry-run] DESKTOP_ID
#
# Reads Exec= of the desktop entry. A Flatpak is stopped with
# `flatpak kill`; anything else by its executable name, for this user
# only: SIGTERM, then SIGKILL after a grace period. A shell, interpreter
# or wrapper (sh, python, wine, env…) is never killed by name, since
# that would hit unrelated programs: exit 3.
# --dry-run prints the action instead of running it.
# Exit: 0 stopped (or nothing was running), 2 no such entry, 3 refused.
set -euo pipefail

dry=0
if [[ "${1:-}" == "--dry-run" ]]; then
    dry=1
    shift
fi
id="${1:-}"
id="${id%.desktop}"
[[ -n "$id" ]] || { echo "usage: launch-stop.sh [--dry-run] DESKTOP_ID" >&2; exit 2; }

# A program started through gtk-launch or modern-launch is named after its
# own binary; these names are shared by many programs.
REFUSE=" sh bash dash zsh fish env sudo pkexec setsid nohup systemd-run xdg-open gtk-launch gio
 python python2 python3 perl ruby node java mono wine wine64 wine-preloader proton umu-run
 flatpak-spawn bwrap modern-launch "

entry_exec() {
    local dir file line in_entry
    local IFS=:
    for dir in ${XDG_DATA_HOME:-$HOME/.local/share} ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do
        file="$dir/applications/$id.desktop"
        [[ -f "$file" ]] || continue
        unset IFS
        in_entry=0
        while IFS= read -r line; do
            case "$line" in
                "[Desktop Entry]") in_entry=1 ;;
                "["*"]") in_entry=0 ;;
                Exec=*) if [[ $in_entry == 1 ]]; then printf '%s\n' "${line#Exec=}"; return 0; fi ;;
            esac
        done <"$file"
        return 1
    done
    return 1
}

run() {
    if [[ $dry == 1 ]]; then
        printf '%s\n' "$*"
        return 0
    fi
    "$@"
}

exec_line=$(entry_exec) || { echo "launch-stop: no desktop entry $id" >&2; exit 2; }

# Words of Exec= without field codes (%u, %F…) and quotes.
read -r -a words <<<"$(printf '%s' "$exec_line" | sed -E 's/%[a-zA-Z]//g; s/"//g')"
i=0
while [[ $i -lt ${#words[@]} ]]; do
    w="${words[$i]}"
    if [[ "$w" == env || "$w" == *=* ]]; then
        i=$((i + 1))
        continue
    fi
    break
done
[[ $i -lt ${#words[@]} ]] || { echo "launch-stop: empty Exec in $id" >&2; exit 3; }
exe="${words[$i]##*/}"

if [[ "$exe" == flatpak ]]; then
    app=""
    for ((j = i + 1; j < ${#words[@]}; j++)); do
        case "${words[$j]}" in
            run | --*) ;;
            *) app="${words[$j]}"; break ;;
        esac
    done
    [[ -n "$app" ]] || { echo "launch-stop: no Flatpak id in $id" >&2; exit 3; }
    run flatpak kill "$app" 2>/dev/null || true
    exit 0
fi

if [[ "$REFUSE" == *" $exe "* || -z "$exe" ]]; then
    echo "launch-stop: $id runs through $exe; not stopping it by name" >&2
    exit 3
fi

# pgrep matches the first 15 characters of the process name.
name="${exe:0:15}"
user="$(id -un)"
if [[ $dry == 1 ]]; then
    printf 'pkill -TERM -x -u %s %s\n' "$user" "$name"
    exit 0
fi
pkill -TERM -x -u "$user" -- "$name" 2>/dev/null || exit 0
for _ in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -x -u "$user" -- "$name" >/dev/null 2>&1 || exit 0
    sleep 0.3
done
pkill -KILL -x -u "$user" -- "$name" 2>/dev/null || true
exit 0
