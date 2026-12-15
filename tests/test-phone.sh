#!/usr/bin/env bash
# Phone Connect (scripts/phone.sh, lib/phone.py) against stub
# kdeconnect-cli and busctl: device list, battery, plugins, and the PC
# commands a phone can run, read from and written to KDE Connect's own
# runcommand config.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PH="$ROOT/scripts/phone.sh"
FAIL=0
err() { printf 'test-phone: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-phone: ok %s\n' "$*"; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/cfg/kdeconnect/abc_123/kdeconnect_runcommand"
cat >"$tmp/bin/kdeconnect-cli" <<'STUB'
#!/usr/bin/env bash
echo "kdeconnect-cli $*" >>"$T/calls"
if [ "$1" = --list-devices ]; then
    printf '%s\n' "- Pixel 8: abc_123 (paired and reachable)" "- Tablet: tab_9 (reachable)" "2 devices found"
fi
STUB
cat >"$tmp/bin/busctl" <<'STUB'
#!/usr/bin/env bash
echo "busctl $*" >>"$T/calls"
case "$*" in
    *"get-property"*"/battery"*" charge") echo "i 82" ;;
    *"get-property"*"/battery"*"isCharging") echo "b true" ;;
    *"get-property"*" type") echo 's "smartphone"' ;;
    *"get-property"*"abc_123"*" supportedPlugins") echo 'as 3 "kdeconnect_battery" "kdeconnect_share" "kdeconnect_unknownthing"' ;;
    *"isPluginEnabled s kdeconnect_clipboard"*) echo "b false" ;;
    *"isPluginEnabled"*) echo "b true" ;;
esac
STUB
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH" T="$tmp" XDG_CONFIG_HOME="$tmp/cfg"
# What KDE Connect's own settings write (QSettings, quoted @ByteArray).
cat >"$tmp/cfg/kdeconnect/abc_123/kdeconnect_runcommand/config" <<'EOF2'
[General]
commands="@ByteArray({\"{a1}\":{\"command\":\"modern volume up\",\"name\":\"Lauter\"},\"{a2}\":{\"command\":\"poweroff\",\"name\":\"Aus\"}})"
EOF2

out="$("$PH" list)"
if python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert [x["id"] for x in d] == ["abc_123", "tab_9"], d
p = d[0]
assert p["paired"] and p["reachable"] and p["battery"] == 82 and p["charging"] is True, p
assert p["plugins"]["kdeconnect_clipboard"] is False and p["plugins"]["kdeconnect_runcommand"] is True, p
assert p["supported"] == ["kdeconnect_share", "kdeconnect_battery"], p
assert not d[1]["paired"] and "plugins" not in d[1] and "supported" not in d[1]
PY
then ok "devices: paired first, battery, plugins, what the phone supports"; else err "list: $out"; fi

out="$("$PH" commands)"
if [ "$out" = '[{"id": "{a1}", "name": "Lauter", "command": "modern volume up"}, {"id": "{a2}", "name": "Aus", "command": "poweroff"}]' ]; then
    ok "reads the commands KDE Connect saved"
else
    err "commands: $out"
fi

: >"$tmp/calls"
"$PH" set-commands '[{"id":"{a1}","name":"Lauter","command":"modern volume up"},{"name":"Pause","command":"modern media play-pause"},{"name":"","command":"x"}]' >/dev/null
out="$("$PH" commands)"
if python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert [x["name"] for x in d] == ["Lauter", "Pause"], d
assert d[0]["id"] == "{a1}" and len(d[1]["id"]) >= 8, d
PY
then ok "writes them back, drops empty rows, keeps ids"; else err "set: $out"; fi

if grep -q 'setPluginEnabled sb kdeconnect_runcommand false' "$tmp/calls" \
    && grep -q 'setPluginEnabled sb kdeconnect_runcommand true' "$tmp/calls"; then
    ok "reloads the plugin so the phone gets the list"
else
    err "no reload: $(cat "$tmp/calls")"
fi

# Newer KDE Connect: the daemon lists the device even when the CLI
# prints nothing the parser knows.
cat >"$tmp/bin/kdeconnect-cli" <<'STUB'
#!/usr/bin/env bash
echo "kdeconnect-cli $*" >>"$T/calls"
STUB
cat >"$tmp/bin/busctl" <<'STUB'
#!/usr/bin/env bash
case "$*" in
    *"org.kde.kdeconnect.daemon devices"*) echo 'as 1 "f00d_77"' ;;
    *"get-property"*" name") echo 's "Galaxy S24"' ;;
    *"get-property"*" isPaired") echo "b true" ;;
    *"get-property"*" isReachable") echo "b true" ;;
    *"get-property"*" type") echo 's "smartphone"' ;;
    *"isPluginEnabled"*) echo "b true" ;;
esac
STUB
chmod +x "$tmp/bin/"*
out="$("$PH" list)"
if python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert len(d) == 1 and d[0]["id"] == "f00d_77" and d[0]["name"] == "Galaxy S24" and d[0]["paired"] and d[0]["reachable"], d
PY
then ok "finds phones over D-Bus too"; else err "dbus list: $out"; fi

if ! "$PH" ring 'bad id;rm' 2>/dev/null; then ok "refuses odd device ids"; else err "odd id accepted"; fi
"$PH" ring abc_123
if grep -q 'kdeconnect-cli -d abc_123 --ring' "$tmp/calls"; then ok "rings the phone"; else err "ring"; fi

# A locked phone does not answer the mount: say so, not a raw error.
cat >"$tmp/bin/busctl" <<'STUB'
#!/usr/bin/env bash
case "$*" in
    *"mountAndWait"*) echo "b false" ;;
    *"getMountError"*) echo "s \"${MOUNT_ERR:-}\"" ;;
esac
STUB
printf '#!/bin/sh\n' >"$tmp/bin/sshfs"
chmod +x "$tmp/bin/"*
out="$(MOUNT_ERR="Failed to mount filesystem: device not responding" "$PH" browse abc_123 || true)"
case "$out" in *'"locked": true'*) ok "a phone that does not answer reads as locked" ;; *) err "locked: $out" ;; esac
out="$(MOUNT_ERR="sshfs finished with exit code 1" "$PH" browse abc_123 || true)"
case "$out" in *'"locked": false'*) ok "other mount errors stay errors" ;; *) err "error: $out" ;; esac

[ "$FAIL" -eq 0 ] || exit 1
