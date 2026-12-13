#!/usr/bin/env bash
# Printing on a fresh install and after updates: CUPS answers on
# cups.socket (started on first use), Avahi finds network printers, and
# nss-mdns lets *.local printer names resolve. Sourced by greetd.sh;
# the packages come from manifests/10-desktop.txt. Idempotent.

# The same edit runs in scripts/lib/printers.py (setup, for machines
# installed before printing existed): mdns_minimal goes in front of the
# first resolve or dns on the hosts: line, once.
PRINTING_NSS_SED='/^hosts:/{/mdns/!s/(resolve|dns)/mdns_minimal [NOTFOUND=return] \1/}'

printing_nsswitch() {
    local f="${1:-/etc/nsswitch.conf}" tmp
    [ -r "$f" ] || return 0
    grep -q 'mdns_minimal' "$f" && return 0
    tmp="$(mktemp)"
    sed -E "$PRINTING_NSS_SED" "$f" >"$tmp"
    if cmp -s "$tmp" "$f"; then
        rm -f "$tmp"
        return 0
    fi
    # Best effort: during the ISO install the file is pinned immutable
    # (calamares-late.sh pin_resolver), and it adds mdns itself once it
    # unpins. A failed edit only means .local names wait for that.
    if [ -w "$f" ]; then
        cat "$tmp" >"$f" 2>/dev/null || log_warn "could not add mdns to $f"
    elif command -v greetd_as_root >/dev/null 2>&1; then
        greetd_as_root install -m 0644 "$tmp" "$f" || log_warn "could not add mdns to $f (left as it was)"
    fi
    rm -f "$tmp"
}

# Installs before this fix wrote /etc/nsswitch.conf and /etc/resolv.conf
# 0600 (calamares-late.sh mktemp + mv). Unreadable for the user, so
# lookups fell back to glibc's defaults and the bug report stopped on them.
printing_etc_readable() {
    local f
    for f in /etc/nsswitch.conf /etc/resolv.conf; do
        [ -f "$f" ] && [ ! -L "$f" ] && [ ! -r "$f" ] || continue
        if command -v greetd_as_root >/dev/null 2>&1; then
            greetd_as_root chmod 0644 "$f" || log_warn "could not make $f readable"
        fi
    done
}

# Avahi does mDNS; resolved answering on the same port made it warn that
# mDNS is unreliable. Installs from before the ISO shipped this file get
# it on their next update (best effort, like the nsswitch edit).
printing_resolved() {
    local src="${REPO_ROOT:-${PROVISION_ROOT:-}}/install/system/resolved/50-modern-avahi.conf"
    local dest=/etc/systemd/resolved.conf.d/50-modern-avahi.conf
    [ -f "$src" ] && [ ! -e "$dest" ] || return 0
    command -v greetd_as_root >/dev/null 2>&1 || return 0
    greetd_as_root install -D -m 0644 "$src" "$dest" || log_warn "could not install $dest"
}

printing_apply() {
    if [ "${DRY_RUN:-0}" != "1" ]; then
        printing_etc_readable
        printing_resolved
    fi
    enable_unit cups.socket optional
    enable_unit avahi-daemon.service optional
    # USB printers that speak IPP (most since 2015) work driverless.
    enable_unit ipp-usb.service optional
    # Only with nss-mdns installed: an unknown module in nsswitch breaks
    # no lookups, but the edit would promise names it cannot deliver.
    if [ -e /usr/lib/libnss_mdns_minimal.so.2 ] && [ "${DRY_RUN:-0}" != "1" ]; then
        printing_nsswitch /etc/nsswitch.conf
    fi
}
