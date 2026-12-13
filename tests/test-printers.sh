#!/usr/bin/env bash
# shellcheck disable=SC2015,SC2016
# scripts/printers.sh against stub CUPS tools: no cupsd, no pkexec, no
# printer. Checks the JSON, the argv the CUPS tools get, and that bad
# names, addresses and options never reach them.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
P="$ROOT/scripts/printers.sh"
FAIL=0
err() { printf 'test-printers: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-printers: ok %s\n' "$*"; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
BIN="$TMP/bin"
mkdir -p "$BIN" "$TMP/state"
CALLS="$TMP/calls"
: >"$CALLS"

stub() { # stub NAME BODY
    printf '#!/usr/bin/env bash\nprintf "%%s\\n" "%s $*" >>"%s"\n%s\n' "$1" "$CALLS" "$2" >"$BIN/$1"
    chmod +x "$BIN/$1"
}
stub lpstat '
case "$*" in
    "-r") echo "scheduler is running" ;;
    "-l -p") printf "printer Office is idle.  enabled since Fri\n\tDescription: HP OfficeJet\n\tLocation: Flur\nprinter Lab now printing Lab-7.  enabled since Fri\n\tDescription: Brother\n" ;;
    "-v") printf "device for Office: ipp://office.local/ipp/print\ndevice for Lab: ipps://lab.local:631/ipp/print\n" ;;
    "-a") printf "Office accepting requests since Fri\nLab not accepting requests since Fri -\n" ;;
    "-d") echo "${LPSTAT_DEFAULT:-system default destination: Office}" ;;
    "-o") printf "Lab-7   bastian   20480   Fri 12 Dec\n" ;;
esac'
stub lp 'echo "request id is Office-12 (1 file(s))"'
stub lpadmin ':'
stub lpoptions ':'
stub cancel ':'
stub ippfind 'printf "Kitchen Printer\tipp://kitchen.local:631/ipp/print\tCanon TS5300\nOffice dup\tipp://office.local/ipp/print\tHP\nEvil\tipp://x;rm -rf /\tX\n"'
# pkexec: record, then run the command (the stubs) like root would.
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "pkexec $*" >>"%s"\ncase "$1" in */bash) exit 0 ;; esac\nexec "$@"\n' "$CALLS" >"$BIN/pkexec"
chmod +x "$BIN/pkexec"

run() { MODERN_PRINT_BIN="$BIN" MODERN_PRINT_PKEXEC="$BIN/pkexec" XDG_STATE_HOME="$TMP/state" "$P" "$@"; }
js() { python3 -c "import json,sys; d=json.loads(sys.stdin.read()); print($1)"; }
called() { grep -qF -- "$1" "$CALLS"; }

# status
out="$(run status)"
[ "$(js 'd["running"] and len(d["printers"])' <<<"$out")" = 2 ] && ok "status lists two printers" || err "status: $out"
[ "$(js 'd["default"]' <<<"$out")" = Office ] && ok "default printer" || err "default: $out"
[ "$(js 'd["printers"][0]["info"]+"|"+d["printers"][0]["location"]+"|"+d["printers"][0]["uri"]' <<<"$out")" = "HP OfficeJet|Flur|ipp://office.local/ipp/print" ] \
    && ok "description, location, uri" || err "details: $out"
[ "$(js 'd["printers"][1]["state"]+"|"+str(d["printers"][1]["accepting"])' <<<"$out")" = "printing|False" ] && ok "printing and not accepting" || err "lab: $out"
[ "$(js 'd["jobs"][0]["id"]+"|"+d["jobs"][0]["printer"]' <<<"$out")" = "Lab-7|Lab" ] && ok "jobs" || err "jobs: $out"

# no CUPS
out="$(MODERN_PRINT_BIN="$TMP/none" XDG_STATE_HOME="$TMP/state" "$P" status)"
[ "$(js 'd["cups"]' <<<"$out")" = False ] && ok "missing CUPS reported" || err "no cups: $out"

# discover: skips known queues and unsafe addresses
out="$(run discover)"
[ "$(js 'len(d["found"])' <<<"$out")" = 1 ] && ok "discover finds one new printer" || err "discover: $out"
[ "$(js 'd["found"][0]["name"]+"|"+d["found"][0]["model"]' <<<"$out")" = "Kitchen_Printer|Canon TS5300" ] && ok "queue name from shown name" || err "discover name: $out"

# add
: >"$CALLS"
out="$(run add Kitchen_Printer ipp://kitchen.local:631/ipp/print "Kitchen Printer")"
[ "$(js 'd["ok"]' <<<"$out")" = True ] && ok "add" || err "add: $out"
called "pkexec $BIN/lpadmin -p Kitchen_Printer -E -v ipp://kitchen.local:631/ipp/print -m everywhere -D Kitchen Printer" \
    && ok "add runs lpadmin driverless under pkexec" || err "add argv: $(cat "$CALLS")"
called "lpoptions" && err "default set although one exists" || ok "existing default kept"
: >"$CALLS"
LPSTAT_DEFAULT="no system default destination" run add First 192.168.1.20 >/dev/null
called "lpadmin -p First -E -v ipp://192.168.1.20/ipp/print" && ok "bare address gets the IPP path" || err "bare host: $(cat "$CALLS")"
called "lpoptions -d First" && ok "first printer becomes the default" || err "first default: $(cat "$CALLS")"

: >"$CALLS"
out="$(run add Office ipp://other.local/ipp/print)"
[ "$(js 'd["name"]' <<<"$out")" = Office_2 ] && called "lpadmin -p Office_2" && ! called "lpadmin -p Office " \
    && ok "existing queue never overwritten" || err "name clash: $out $(cat "$CALLS")"

# refusals never reach a CUPS tool
: >"$CALLS"
for bad in "add -bad ipp://x/" "add ok 'ipp://x;reboot'" "add ok http://x/" "add ok file:///etc/passwd" "add 'a b' ipp://x/" \
    "remove ../x" "default -x" "test 'x y'" "cancel 'x;y'" "print /etc/hostname Office 0 one color ''" \
    "print /etc/hostname Office 2 both color ''" "print /etc/hostname Office 1 one color 1-a" "print /nonexistent Office 1 one color ''"; do
    out="$(eval run "$bad" || true)"
    [ "$(js 'd["ok"]' <<<"$out")" = False ] || err "accepted: $bad -> $out"
done
[ -s "$CALLS" ] && err "a refused call reached a tool: $(cat "$CALLS")" || ok "bad input refused before any tool"
grep -q "add failed: name" "$TMP/state/modern/printers.log" && ok "failures logged for bug reports" || err "no printers.log"

# remove, default, cancel, test
: >"$CALLS"
run remove Lab >/dev/null && called "pkexec $BIN/lpadmin -x Lab" && ok "remove under pkexec" || err "remove: $(cat "$CALLS")"
run default Lab >/dev/null && called "lpoptions -d Lab" && ! called "pkexec $BIN/lpoptions" && ok "default per user, no password" || err "default: $(cat "$CALLS")"
run cancel Lab-7 >/dev/null && called "cancel Lab-7" && ok "cancel" || err "cancel: $(cat "$CALLS")"

# print
: >"$CALLS"
printf 'hello\n' >"$TMP/-n 5.txt"
out="$(run print "$TMP/-n 5.txt" Office 2 long mono 1-3,5)"
[ "$(js 'd["job"]' <<<"$out")" = Office-12 ] && ok "print returns the job" || err "print: $out"
called "lp -d Office -n 2 -t -n 5.txt -o sides=two-sided-long-edge -o print-color-mode=monochrome -o fit-to-page -o page-ranges=1-3,5 -- $TMP/-n 5.txt" \
    && ok "print options and -- before the file" || err "print argv: $(cat "$CALLS")"

# unsaved editor text on stdin: printed under its title, copy removed
: >"$CALLS"
out="$(printf 'draft text\n' | XDG_RUNTIME_DIR="$TMP" run print - Office 1 one color "" "Notes.txt")"
[ "$(js 'd["ok"]' <<<"$out")" = True ] && called "-t Notes.txt" && ok "stdin text printed with its title" || err "stdin: $out $(cat "$CALLS")"
ls "$TMP"/print-* >/dev/null 2>&1 && err "temporary copy left behind" || ok "temporary copy removed"

# setup: one pkexec call with the fixed script
: >"$CALLS"
run setup >/dev/null && called "pkexec /usr/bin/bash -c" && ok "setup is one pkexec call" || err "setup: $(cat "$CALLS")"

# Fresh installs: packages in the manifest, units enabled.
for pkg in cups cups-filters ghostscript avahi nss-mdns ipp-usb; do
    grep -qE "^$pkg([[:space:]]|$)" "$ROOT/install/manifests/10-desktop.txt" || err "$pkg missing from 10-desktop.txt"
done
grep -q "enable_unit cups.socket" "$ROOT/install/lib/printing.sh" && grep -q "enable_unit avahi-daemon.service" "$ROOT/install/lib/printing.sh" && grep -q "^    printing_apply" "$ROOT/install/lib/greetd.sh" \
    && ok "install enables cups and avahi" || err "units not enabled at install"

# nsswitch edit: idempotent and keeps the rest of the line.
NSS="$TMP/nsswitch.conf"
printf 'passwd: files systemd\nhosts: mymachines resolve [!UNAVAIL=return] files myhostname dns\n' >"$NSS"
# shellcheck source=../install/lib/printing.sh
source "$ROOT/install/lib/printing.sh"
printing_nsswitch "$NSS"; printing_nsswitch "$NSS"
[ "$(grep -c mdns_minimal "$NSS")" = 1 ] && grep -q '^hosts: mymachines mdns_minimal \[NOTFOUND=return\] resolve \[!UNAVAIL=return\] files myhostname dns$' "$NSS" \
    && ok "nsswitch gets mdns once, before resolve" || err "nsswitch: $(cat "$NSS")"

# During the ISO install the file is immutable and only root may write:
# the edit fails, the install goes on (it stopped Calamares before).
LOCKED_DIR="$(mktemp -d)"
chmod 0755 "$LOCKED_DIR"
LOCKED="$LOCKED_DIR/nsswitch.conf"
printf 'hosts: files dns\n' >"$LOCKED"
chmod 0444 "$LOCKED"
cp "$ROOT/install/lib/printing.sh" "$LOCKED_DIR/printing.sh"
chmod 0644 "$LOCKED_DIR/printing.sh"
cat >"$LOCKED_DIR/run.sh" <<'X'
set -euo pipefail
log_warn() { printf 'WARN %s\n' "$*"; }
greetd_as_root() { echo "install: cannot remove '/etc/nsswitch.conf': Operation not permitted" >&2; return 1; }
source "$1/printing.sh"
printing_nsswitch "$1/nsswitch.conf"
echo survived
X
# The user's side of an install: root could write the file directly.
as_user=(bash)
[ "$(id -u)" != 0 ] || as_user=(setpriv --reuid=65534 --regid=65534 --clear-groups bash)
if out="$("${as_user[@]}" "$LOCKED_DIR/run.sh" "$LOCKED_DIR" 2>&1)" && grep -q survived <<<"$out" \
    && grep -q 'could not add mdns' <<<"$out" && [ "$(cat "$LOCKED")" = 'hosts: files dns' ]; then
    ok "a locked nsswitch.conf is a warning, not a failed install"
else
    err "locked nsswitch.conf: $out"
fi
rm -rf "$LOCKED_DIR"
RES="$ROOT/install/system/resolved/50-modern-avahi.conf"
grep -qx 'MulticastDNS=no' "$RES" && grep -qx 'LLMNR=no' "$RES" \
    && grep -q 'install/system/resolved/50-modern-avahi.conf' "$ROOT/install/system/provision-iso.sh" \
    && grep -q '^    printing_resolved$\|        printing_resolved$' "$ROOT/install/lib/printing.sh" \
    && ok "resolved leaves mDNS to avahi (fresh installs and updates)" || err "resolved drop-in for avahi missing"
grep -q "mdns_minimal \[NOTFOUND=return\]" "$ROOT/iso/airootfs/usr/lib/modern/calamares-late.sh" \
    && awk '/^restore_boot_dns\(\)/,/^}/' "$ROOT/iso/airootfs/usr/lib/modern/calamares-late.sh" | grep -q 'chattr -i' \
    && ok "the installer adds mdns after it unpins nsswitch.conf" || err "calamares-late must add mdns after unpinning"

# QML refuses a method named like a JS global ("Illegal method name"),
# and one bad Service takes the whole shell down with it.
QML="$ROOT/stow/shell/.config/quickshell/modern"
if bad="$(grep -rnE '^\s*function (print|gc|eval|qsTr|qsTranslate|escape|unescape|isNaN|isFinite|parseInt|parseFloat|decodeURI|encodeURI|decodeURIComponent|encodeURIComponent)\(' --include='*.qml' "$QML")"; then
    err "QML method named like a JS global: $bad"
else
    ok "no QML method is named like a JS global"
fi

exit "$FAIL"
