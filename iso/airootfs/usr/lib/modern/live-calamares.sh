#!/usr/bin/env bash
# Cage shows one Wayland client. That client must be Xwayland so a
# root X11 Calamares can map. liveuser cannot sudo onto cage's Wayland
# socket; Hyprland-as-root never painted.
set -euo pipefail

# Xwayland is the process that turns a keycode into a character.
# Cage's keymap is the one it uses, and setxkbmap only changes the
# names a query prints. The helper has to stay loaded here. Calamares
# and openbox are X clients and drop it in the block below.

if [ -d /run/modern/installer ] && [ -w /run/modern/installer ]; then
    log=/run/modern/installer/calamares.log
else
    log=/tmp/live-calamares.log
fi
note() {
    printf '%s\n' "$*" >>"$log" 2>/dev/null || true
    if [ -w /dev/ttyS0 ]; then
        printf '%s\n' "$*" >/dev/ttyS0 || true
    fi
}

display="${DISPLAY:-:0}"
n="${display#:}"
sock="/tmp/.X11-unix/X${n}"
export DISPLAY="$display"

(
    # These are X clients. The helper is for Xwayland, which is still
    # the process outside this block.
    unset LD_PRELOAD
    unset MODERN_XKB_PUSH_X
    i=0
    while [ ! -S "$sock" ]; do
        i=$((i + 1))
        [ "$i" -ge 50 ] && { note "Xwayland socket missing"; exit 1; }
        sleep 0.1
    done
    # Calamares takes seconds to load, and the screen would be black until
    # then. It ends itself once the installer window is there.
    splash_pid=""
    splash() {
        local colors=()
        [ -x /usr/lib/modern/live-splash ] || return 0
        read -ra colors 2>/dev/null </etc/calamares/branding/modern/splash.colors || true
        /usr/lib/modern/live-splash "${colors[@]}" >>"$log" 2>&1 &
        splash_pid=$!
    }
    splash
    xhost +SI:localuser:root >>"$log" 2>&1 || true
    if command -v openbox >/dev/null 2>&1; then
        # Cage treats Xwayland as one client, so X11 windows have no
        # decorations unless a WM runs. Firefox Support/Issues needs a
        # close button; Calamares stays undecorated in openbox-rc.xml.
        openbox --config-file /etc/modern/openbox-rc.xml >>"$log" 2>&1 &
        sleep 0.2
    fi
    (
        i=0
        while [ "$i" -lt 120 ]; do
            if pgrep -x calamares >/dev/null 2>&1; then
                note "modern-ci: calamares"
                exit 0
            fi
            i=$((i + 1))
            sleep 1
        done
    ) &
    note "uid=$(id -u) DISPLAY=$display sudo calamares xcb"
    # The kernel lets only root read these entries, and this is liveuser.
    if sudo -n test -r /sys/firmware/qemu_fw_cfg/by_name/opt/org.modernos/unattended/raw \
        || grep -qw modern.unattended /proc/cmdline 2>/dev/null; then
        if [ "$(id -u)" -eq 0 ]; then
            mkdir -p /etc/calamares
            : >/etc/calamares/unattended
        else
            sudo -n mkdir -p /etc/calamares
            sudo -n touch /etc/calamares/unattended
        fi
        note "modern-ci: unattended"
        if [ "$(id -u)" -eq 0 ]; then
            note "$(/usr/lib/modern/live-encrypt.sh 2>&1 || true)"
            note "$(/usr/lib/modern/live-choices.sh 2>&1 || true)"
        else
            note "$(sudo -n /usr/lib/modern/live-encrypt.sh 2>&1 || true)"
            note "$(sudo -n /usr/lib/modern/live-choices.sh 2>&1 || true)"
        fi
        # The test VM shows on its serial port what the installer does.
        if [ -w /dev/ttyS0 ]; then
            # ttyS0 is open to liveuser; sudo is for the log.
            # shellcheck disable=SC2024
            sudo -n tail -n +1 -F /root/.cache/calamares/session.log >/dev/ttyS0 2>/dev/null &
        fi
    fi
    # The test VM can pick the language of the first page (live-choices.sh).
    lang_env=()
    if [ -r /etc/calamares/unattended-lang ]; then
        lang="$(cat /etc/calamares/unattended-lang)"
        lang_env=(LANG="$lang.UTF-8" LANGUAGE="${lang%%_*}")
    fi
    # Cancel quits the process. Start it again until Restart marks a reboot.
    finished=/run/modern-install-finished
    tries=0
    while [ ! -e "$finished" ]; do
        set +e
        if [ "$(id -u)" -eq 0 ]; then
            /usr/bin/env -u WAYLAND_DISPLAY "${lang_env[@]}" QT_QPA_PLATFORM=xcb \
                /usr/bin/calamares "$@" >>"$log" 2>&1
        else
            # log is liveuser-writable; sudo only wraps calamares.
            # shellcheck disable=SC2024
            sudo -n /usr/bin/env -u WAYLAND_DISPLAY -u QT_QPA_PLATFORMTHEME \
                "${lang_env[@]}" DISPLAY="$display" QT_QPA_PLATFORM=xcb /usr/bin/calamares "$@" >>"$log" 2>&1
        fi
        rc=$?
        set -e
        note "calamares exited $rc"
        # It quit before it had a window.
        [ -z "$splash_pid" ] || kill "$splash_pid" 2>/dev/null || true
        if [ -e "$finished" ]; then
            break
        fi
        tries=$((tries + 1))
        if [ "$tries" -ge 8 ]; then
            note "calamares restart limit"
            break
        fi
        note "restarting installer"
        splash
        sleep 0.4
    done
    if [ -s "$log" ] && [ -w /dev/ttyS0 ]; then
        tail -n 40 "$log" >/dev/ttyS0 || true
    fi
) &

# Without -nokeymap, Cage's keymap replaces whatever setxkbmap just
# compiled, so the query can say "de" while the next key is still US.
# This Xwayland does not call libxkbcommon, so a preload cannot
# translate the key. Ignoring the compositor map leaves setxkbmap in
# charge, which is the layout the keyboard page already applies.
note "exec Xwayland -nokeymap -noreset $display"
exec Xwayland -nokeymap -noreset "$display"
