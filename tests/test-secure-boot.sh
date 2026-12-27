#!/usr/bin/env bash
# scripts/secure-boot.sh with a stand-in sbctl: the firmware gets keys only
# when every boot file is signed, and Microsoft's always go with them.
# Also: a signed kernel still counts as the packaged one (kernel-boot.sh).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAIL=0
err() { printf 'test-secure-boot: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-secure-boot: ok %s\n' "$*"; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/modern-sb-XXXXXX")"
trap 'rm -rf "${TMP:?}"' EXIT
export MODERN_SB_ROOT="$TMP/root" MODERN_SB_EFIVARS="$TMP/efivars" SB_STATE="$TMP/state"
mkdir -p "$TMP/bin" "$TMP/efivars" "$SB_STATE" "$TMP/root/usr/lib/systemd/boot/efi" \
    "$TMP/root/boot/loader" "$TMP/root/boot/EFI/systemd" "$TMP/root/boot/EFI/BOOT" \
    "$TMP/root/boot/EFI/Microsoft" "$TMP/root/boot/modern-keep" "$TMP/root/boot/abc/7.3-zen"
for f in usr/lib/systemd/boot/efi/systemd-bootx64.efi boot/EFI/systemd/systemd-bootx64.efi boot/EFI/BOOT/BOOTX64.EFI \
    boot/vmlinuz-linux-zen boot/modern-keep/vmlinuz boot/abc/7.3-zen/linux boot/EFI/Microsoft/bootmgfw.efi; do
    printf 'x\n' >"$TMP/root/$f"
done
cat >"$TMP/bin/sbctl" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$SB_STATE/log"
is() { [ -e "$SB_STATE/$1" ] && echo true || echo false; }
case "$1" in
    status) printf '{"installed":%s,"setup_mode":%s,"secure_boot":%s}\n' "$(is installed)" "$(is setup)" "$(is on)" ;;
    create-keys) : >"$SB_STATE/installed" ;;
    sign) for last; do :; done; [ "${SB_BROKEN:-}" = "$last" ] || echo "$last" >>"$SB_STATE/signed" ;;
    verify) for last; do :; done
        if grep -qxF "$last" "$SB_STATE/signed" 2>/dev/null; then s=1; else s=0; fi
        printf '[{"file_name":"%s","is_signed":%s}]\n' "$last" "$s" ;;
    enroll-keys) : >"$SB_STATE/enrolled" ;;
esac
STUB
chmod +x "$TMP/bin/sbctl"
export PATH="$TMP/bin:$PATH"
SB="$ROOT/scripts/secure-boot.sh"

rc=0; bash "$SB" enable >"$TMP/o" 2>&1 || rc=$?
if [ "$rc" = 3 ] && grep -q 'Nothing was changed' "$TMP/o" && ! grep -Eq '^(create-keys|sign|enroll)' "$SB_STATE/log"; then
    ok "outside setup mode it explains the way and changes nothing"
else
    err "outside setup mode: rc=$rc $(cat "$TMP/o")"
fi

: >"$SB_STATE/setup"
if SB_BROKEN="$TMP/root/boot/modern-keep/vmlinuz" bash "$SB" enable >"$TMP/o" 2>&1; then
    err "keys were enrolled although the recovery kernel is not signed"
elif [ ! -e "$SB_STATE/enrolled" ] && grep -q 'NOT SIGNED .*modern-keep' "$TMP/o"; then
    ok "one unsigned boot file stops it before the firmware is touched"
else
    err "unsigned file: $(cat "$TMP/o")"
fi

: >"$SB_STATE/log"
if bash "$SB" enable >"$TMP/o" 2>&1 && grep -qx 'enroll-keys --microsoft' "$SB_STATE/log" \
    && grep -q 'sign -s -o .*systemd-bootx64.efi.signed' "$SB_STATE/log" \
    && grep -qx "$TMP/root/boot/abc/7.3-zen/linux" "$SB_STATE/signed" \
    && ! grep -q Microsoft/ "$SB_STATE/signed"; then
    ok "all boot files are signed, then the keys go in with Microsoft's"
else
    err "enable: $(cat "$TMP/o" "$SB_STATE/log")"
fi

rm -f "$SB_STATE/setup" "$SB_STATE/enrolled"; : >"$SB_STATE/on"
if bash "$SB" enable >"$TMP/o" 2>&1 && [ ! -e "$SB_STATE/enrolled" ]; then
    ok "with Secure Boot already on it only checks the signatures"
else
    err "already on: $(cat "$TMP/o")"
fi

# A stand-in PE file: signing changes the checksum and the certificate
# entry in the header and appends the certificate.
python3 - "$TMP" <<'PY'
import struct, sys
d = bytearray(b"MZ" + b"\0" * 58 + struct.pack("<I", 128) + b"\0" * 64 + b"PE\0\0" + bytes(range(256)) * 40)
open(sys.argv[1] + "/plain", "wb").write(d)
s = bytearray(d)
s[128 + 88:128 + 92] = b"\1\2\3\4"
s[128 + 168:128 + 176] = b"\5\6\7\1\5\6\7\1"
open(sys.argv[1] + "/signed", "wb").write(s + b"CERT" * 300)
s[5000] ^= 255
open(sys.argv[1] + "/other", "wb").write(s + b"CERT" * 300)
PY
# shellcheck source=../install/lib/kernel-boot.sh
source "$ROOT/install/lib/kernel-boot.sh"
if kernel_boot_same_kernel "$TMP/plain" "$TMP/signed" && kernel_boot_same_kernel "$TMP/signed" "$TMP/plain" \
    && ! kernel_boot_same_kernel "$TMP/plain" "$TMP/other"; then
    ok "a signed kernel is recognised as the packaged one, another is not"
else
    err "kernel_boot_same_kernel mistakes a signed kernel"
fi

[ "$FAIL" -eq 0 ] || exit 1
printf 'test-secure-boot: ok\n'
