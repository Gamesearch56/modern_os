#!/usr/bin/env bash
# Settings of Arch's live image that installers up to v0.9.18 left on the
# installed system: the journal in memory only, lid and sleep key ignored
# at the login screen, root sign-in over SSH, a second mDNS responder.
# New installs drop them in calamares-late.sh (LIVE_ONLY_PATHS).
# Source, never execute. Needs log.sh and ui.sh for prune_live_leftovers;
# root (update-apply.sh) only calls remove_live_leftovers.

# PATH TEXT: removed only while it still says what the live image wrote, so
# a file somebody made since stays.
LIVE_LEFTOVERS=(
    "etc/systemd/journald.conf.d/volatile-storage.conf Storage=volatile"
    "etc/systemd/logind.conf.d/do-not-suspend.conf HandleLidSwitch=ignore"
    "etc/ssh/sshd_config.d/10-archiso.conf PermitRootLogin"
    "etc/systemd/resolved.conf.d/archiso.conf archiso"
    "etc/motd Installation_guide"
)

live_leftovers() {
    local root="${MODERN_LEFTOVERS_ROOT:-}" entry path text
    for entry in "${LIVE_LEFTOVERS[@]}"; do
        path="${entry%% *}"
        text="${entry#* }"
        [ -f "$root/$path" ] && [ ! -L "$root/$path" ] || continue
        grep -qF -- "$text" "$root/$path" 2>/dev/null && printf '%s\n' "$path"
    done
    return 0
}

remove_live_leftovers() {
    local root="${MODERN_LEFTOVERS_ROOT:-}" path
    while IFS= read -r path; do
        [ -n "$path" ] || continue
        rm -f -- "${root:-}/${path:?}"
        printf 'live-leftovers: removed /%s\n' "$path"
    done < <(live_leftovers)
    install -d -m 2755 "$root/var/log/journal"
    chgrp systemd-journal "$root/var/log/journal" 2>/dev/null || true
}

prune_live_leftovers() {
    [ "${DOTFILES_ONLY:-0}" -eq 1 ] && return 0
    [ -n "$(live_leftovers)" ] || return 0
    if [ -n "${MODERN_ROOT_PLAN:-}" ] && [ "${DRY_RUN:-0}" -eq 0 ]; then
        printf 'live-leftovers\n' >>"$MODERN_ROOT_PLAN"
        log_info "deferred removing settings of the live image to the update's root step"
        return 0
    fi
    log_info "Removing settings the installer left from the live image"
    run sudo bash -c 'source "$1" && remove_live_leftovers' _ "$REPO_ROOT/install/lib/live-leftovers.sh" \
        || log_warn "could not remove the live image's settings"
}
