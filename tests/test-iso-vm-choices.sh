#!/usr/bin/env bash
# The VM install test picks other things than the installer's defaults.
# Here without a VM: the picks reach the installer and the guest check, a
# real computer never sees them, and every program on offer is in a run.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP:?}"' EXIT
FAIL=0
ok() { printf 'test-iso-vm-choices: ok %s\n' "$*"; }
err() { printf 'test-iso-vm-choices: FAIL %s\n' "$*" >&2; FAIL=1; }

LIVE="$ROOT/iso/airootfs/usr/lib/modern/live-choices.sh"
CI="$ROOT/scripts/ci-vm-install.sh"
mkdir -p "$TMP/cal/modules"
reset_conf() { cp "$ROOT/iso/airootfs/etc/calamares/modules/"{partition,users}.conf "$TMP/cal/modules/"; }
reset_conf
MODERN_CHOICES="$TMP/none" MODERN_CHOICES_DIR="$TMP/cal" bash "$LIVE"
if [ "$(ls "$TMP/cal")" = modules ] && grep -q '^defaultFileSystemType: "btrfs"$' "$TMP/cal/modules/partition.conf" \
    && grep -q '^doAutologin: false$' "$TMP/cal/modules/users.conf"; then
    ok "a real computer keeps the defaults"
else
    err "live-choices.sh changed something without the QEMU entry"
fi
printf 'lang=de_DE;fs=ext4;autologin=yes;programs=steam+discord' >"$TMP/choices"
MODERN_CHOICES="$TMP/choices" MODERN_CHOICES_DIR="$TMP/cal" bash "$LIVE" >/dev/null
if [ "$(cat "$TMP/cal/unattended-lang")" = de_DE ] \
    && [ "$(paste -sd, "$TMP/cal/unattended-programs")" = steam,discord ] \
    && grep -q '^defaultFileSystemType: "ext4"$' "$TMP/cal/modules/partition.conf" \
    && grep -q '^doAutologin: true$' "$TMP/cal/modules/users.conf"; then
    ok "language, file system and programs reach the installer"
else
    err "live-choices.sh lost a choice"
fi
printf 'lang=de_DE;colour=red' >"$TMP/choices"
if MODERN_CHOICES="$TMP/choices" MODERN_CHOICES_DIR="$TMP/cal" bash "$LIVE" >/dev/null; then
    err "an unknown choice must fail, or the test checks nothing"
else
    ok "a misspelled choice is an error"
fi

# What the installer offers and what the runs install.
offered="$(sed -nE 's/.*addRow\( QStringLiteral\( "([^"]+)" \).*/\1/p' \
    "$ROOT/iso/releng/calamares-modernapps/ModernAppsPage.cpp" | sort)"
tested="$(sed -nE 's/.*programs=([a-z+-]+).*/\1/p' "$CI" | tr '+' '\n' | sort -u)"
# battlenet: its download comes from Blizzard, and an outage there must not
# stop a release.
missing="$(comm -23 <(printf '%s\n' "$offered") <(printf '%s\nbattlenet\n' "$tested" | sort))"
unchecked=""
while IFS= read -r id; do
    grep -Eq "^ +([a-z|-]+\|)?$id(\||\))" "$ROOT/scripts/lib/iso-firstboot.sh" || unchecked="$unchecked $id"
done <<<"$tested"
if [ -n "$offered" ] && [ -z "$missing" ] && [ -z "$unchecked" ]; then
    ok "every optional program is installed in a run and checked afterwards"
else
    err "not in a run of ci-vm-install.sh: ${missing:-none}; no check in iso-firstboot.sh:${unchecked:- none}"
fi
filesystems="$(sed -nE 's/^availableFileSystemTypes: \[(.*)\]$/\1/p' \
    "$ROOT/iso/airootfs/etc/calamares/modules/partition.conf" | tr -d '" ' | tr ',' '\n')"
for fs in $filesystems; do
    [ "$fs" = btrfs ] || grep -q "fs=$fs" "$CI" || err "no run installs $fs"
done
for need in '--encrypt' '--bios' 'lang=de_DE' 'autologin=yes'; do
    grep -q -- "$need" "$CI" || err "no run uses $need"
done

# iso-qemu.sh with a stand-in for QEMU.
mkdir -p "$TMP/bin" "$TMP/out"
cat >"$TMP/bin/qemu-system-x86_64" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@"
STUB
printf '#!/usr/bin/env bash\nexit 0\n' >"$TMP/bin/qemu-img"
chmod +x "$TMP/bin/"*
: >"$TMP/out/vm-disk.qcow2"
vm() { PATH="$TMP/bin:$PATH" MODERN_ISO_OUT="$TMP/out" "$ROOT/scripts/iso-qemu.sh" --headless --no-iso --bios "$@"; }
picks="lang=de_DE;fs=ext4;programs=steam+discord"
args="$(vm --unattended --choices "$picks")"
if grep -Fxq "name=opt/org.modernos/choices,string=$picks" <<<"$args" && ! grep -q pflash <<<"$args"; then
    ok "iso-qemu.sh passes the choices on and can start without UEFI"
else
    err "iso-qemu.sh --choices/--bios"
fi
unit="$(vm --first-boot-test --choices "$picks" --encrypt x \
    | sed -nE 's/.*extra-unit\.modern-vmtest\.service=(.*)$/\1/p' | base64 -d)"
if grep -Fxq "Environment=\"MODERN_VMTEST_CHOICES=$picks\"" <<<"$unit" \
    && grep -Fxq 'Environment=MODERN_VMTEST_BIOS=1' <<<"$unit" \
    && grep -Fxq 'Environment=MODERN_VMTEST_CRYPT=1' <<<"$unit" \
    && sed -nE 's/.*echo ([A-Za-z0-9+\/=]+) .*/\1/p' <<<"$unit" | base64 -d | gzip -d \
    | cmp -s - "$ROOT/scripts/lib/iso-firstboot.sh"; then
    ok "the installed system knows what it is checked for"
else
    err "the first boot does not get the choices"
fi

# The checks themselves, against a made-up home.
eval "$(sed -n '/^choice() {/,/^}/p; /^program() {/,/^}/p; /^config_is() /p' "$ROOT/scripts/lib/iso-firstboot.sh")"
# Used by the functions above.
# shellcheck disable=SC2034
{ SYS="$TMP/sys"; USER_NAME=modern; CONFIG="$TMP/config.json"; MODERN_VMTEST_CHOICES="$picks"; }
printf '{"language":{"ui":"de"}}' >"$TMP/config.json"
mkdir -p "$TMP/sys/home/modern/.local/share/applications"
if [ "$(choice lang en_US)" = de_DE ] && [ "$(choice missing none)" = none ] \
    && config_is .language.ui de && ! config_is .language.ui en \
    && ! program whatsapp \
    && { echo x >"$TMP/sys/home/modern/.local/share/applications/whatsapp.desktop"; program whatsapp; }; then
    ok "the first-boot checks tell right from wrong"
else
    err "a first-boot check accepts anything"
fi

# What somebody in front of a German keyboard presses for y, z and -.
eval "$(sed -n '/^key_for() {/,/^}/p' "$ROOT/tests/test-iso-qemu-install.sh")"
choices="$picks"
german="$(key_for y)$(key_for z)$(key_for -)$(key_for 7)"
# shellcheck disable=SC2034
choices=""
if [ "$german" = zyslash7 ] && [ "$(key_for y)$(key_for z)$(key_for -)" = yzminus ]; then
    ok "the disk password is typed on the chosen keyboard"
else
    err "keys: $german"
fi
[ "$FAIL" -eq 0 ]
