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
    if [ -w "$f" ]; then
        cat "$tmp" >"$f"
    elif command -v greetd_as_root >/dev/null 2>&1; then
        greetd_as_root install -m 0644 "$tmp" "$f"
    fi
    rm -f "$tmp"
}

printing_apply() {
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
