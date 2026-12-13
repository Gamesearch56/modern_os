#!/usr/bin/env bash
# The image is accompanied by a three-year source offer and a package list.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OFFER="$ROOT/scripts/source-offer.sh"
FAIL=0
err() { printf 'test-source-offer: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-source-offer: ok %s\n' "$1"; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/modern-offer-XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
printf 'bash 5.2.037-1\nvim 9.1.0-1\n' >"$TMP/pkgs"
"$OFFER" --packages "$TMP/pkgs" --tag v0.8.16 --date 2026-11-24 --out "$TMP/out"
text="$(cat "$TMP/out/v0.8.16-SOURCE-OFFER.txt")"
list="$(cat "$TMP/out/v0.8.16-PACKAGES.txt")"
if printf '%s\n' "$text" | grep -Fq 'three years' \
    && printf '%s\n' "$text" | grep -Fq 'v0.8.16' \
    && printf '%s\n' "$text" | grep -Fq 'archive.archlinux.org' \
    && printf '%s\n' "$text" | grep -Fq 'github.com/Gamesearch56/modern_os' \
    && printf '%s\n' "$list" | grep -Fxq 'bash 5.2.037-1'; then
    ok "the offer names the release, the archive and a way to ask"
else
    err "offer text or package list is incomplete"
fi

python3 - <<PY
import sys
sys.path.insert(0, "$ROOT/iso/airootfs/usr/lib/modern")
from install_optional import packages_for
got = packages_for(["steam", "nvidia-proprietary"])
assert got == ["nvidia-open-dkms", "nvidia-utils", "steam", "lib32-nvidia-utils"], got
assert packages_for([]) == []
assert "vivaldi" not in packages_for(["steam", "spotify-launcher", "discord", "proton-suite", "nvidia-proprietary"])
assert packages_for(["proton-suite"]) == ["proton-vpn-gtk-app"]
assert packages_for(["whatsapp"]) == []
assert packages_for(["battlenet"]) == []
assert packages_for(["battlenet", "discord"]) == ["discord"]
print("test-source-offer: ok ticked programs become download names")

import os, tempfile
from install_optional import fetch_battlenet

class _Ok:
    returncode = 0

_calls = []

def _curl(cmd, **_kw):
    _calls.append(cmd)
    out = cmd[cmd.index("-o") + 1]
    with open(out, "wb") as handle:
        handle.write(b"MZ")
    return _Ok()

tmp = tempfile.mkdtemp()
user = "ada"
os.makedirs(os.path.join(tmp, "home", user))
os.makedirs(os.path.join(tmp, "etc"))
with open(os.path.join(tmp, "etc", "passwd"), "w", encoding="utf-8") as handle:
    handle.write("ada:x:1000:1000::/home/ada:/bin/bash\n")
assert fetch_battlenet(tmp, user, run=_curl) is None
dest = os.path.join(tmp, "home", user, ".cache", "modern", "Battle.net-Setup.exe")
assert open(dest, "rb").read() == b"MZ"
entry = os.path.join(tmp, "home", user, ".local", "share", "applications", "battlenet.desktop")
assert os.path.isfile(entry)
assert fetch_battlenet(tmp, user, run=_curl) is None
assert len(_calls) == 1
print("test-source-offer: ok a ticked Battle.net downloads its setup once")
PY

conf="$ROOT/iso/airootfs/etc/calamares/settings.conf"
if grep -Fq 'modernapps' "$conf" && awk '
    /modernapps$/ { seen = 1 }
    /summary$/ { if (seen) ok = 1 }
    END { exit ok ? 0 : 1 }
' "$conf" && awk '
    /latedesktop/ { seen = 1 }
    /modernappsjob/ { if (seen) ok = 1 }
    END { exit ok ? 0 : 1 }
' "$conf"; then
    ok "the program list is before confirmation and the download is after install"
else
    err "settings.conf step order"
fi

# Proton Suite and WhatsApp are web apps: only a tick (or `modern webapps
# add`) puts them in the launcher.
if python3 - <<PY
import os, sys, tempfile, shutil
sys.path.insert(0, "$ROOT/iso/airootfs/usr/lib/modern")
from install_optional import webapps_for, add_webapps
assert webapps_for([]) == []
assert webapps_for(["proton-suite"]) == ["proton-mail", "proton-calendar", "proton-drive", "proton-pass"]
assert webapps_for(["whatsapp", "steam"]) == ["whatsapp"]
root = tempfile.mkdtemp()
os.makedirs(os.path.join(root, "etc"))
open(os.path.join(root, "etc", "passwd"), "w").write("ana:x:%d:%d::/home/ana:/bin/bash\n" % (os.getuid(), os.getgid()))
shutil.copytree("$ROOT/install/webapps", os.path.join(root, "home/ana/modern_os/install/webapps"))
assert add_webapps(root, "ana", webapps_for(["whatsapp"])) is None
apps = os.path.join(root, "home/ana/.local/share/applications")
assert sorted(os.listdir(apps)) == ["whatsapp.desktop"], os.listdir(apps)
assert add_webapps(root, "ana", ["nope"]) is not None
shutil.rmtree(root)
PY
then ok "Proton Suite and WhatsApp add only their web apps"; else err "web apps for the Proton Suite and WhatsApp ticks"; fi
for f in proton-mail proton-calendar proton-drive proton-pass whatsapp; do
    if [ -e "$ROOT/stow/xdg/.local/share/applications/$f.desktop" ]; then err "$f must not ship for every install"; fi
    [ -f "$ROOT/install/webapps/$f.desktop" ] || err "install/webapps/$f.desktop missing"
done
ok "web apps are not part of every install"

# An update keeps the web apps an older install had through the xdg links.
H="$(mktemp -d)"
mkdir -p "$H/.local/share/applications"
ln -s "../../../modern_os/stow/xdg/.local/share/applications/whatsapp.desktop" "$H/.local/share/applications/whatsapp.desktop"
(
    # shellcheck source=../install/lib/webapps.sh
    source "$ROOT/install/lib/webapps.sh"
    webapps_keep "$H"
)
if [ -f "$H/.local/share/applications/whatsapp.desktop" ] && [ ! -L "$H/.local/share/applications/whatsapp.desktop" ] \
    && [ ! -e "$H/.local/share/applications/proton-mail.desktop" ]; then
    ok "an update turns an old web app link into a copy and adds nothing"
else
    err "webapps_keep: $(ls -la "$H/.local/share/applications")"
fi
HOME="$H" "$ROOT/scripts/webapps.sh" add proton-suite
if [ -f "$H/.local/share/applications/proton-pass.desktop" ]; then ok "modern webapps add proton-suite"; else err "webapps.sh add proton-suite"; fi
if HOME="$H" "$ROOT/scripts/webapps.sh" add ../x 2>/dev/null; then err "webapps.sh accepted a path"; else ok "webapps.sh refuses an unknown name"; fi
rm -rf "$H"
# The App Store lists them as webapp-<id>: install and remove without pacman.
H2="$(mktemp -d)"
row() { HOME="$H2" XDG_DATA_HOME="$H2/.local/share" "$ROOT/scripts/pkg-info.sh" webapp-whatsapp; }
if row | grep -q '"installed": false' \
    && HOME="$H2" XDG_DATA_HOME="$H2/.local/share" "$ROOT/scripts/pkg-mutate.sh" install webapp-whatsapp \
    && row | grep -q '"installed": true' \
    && HOME="$H2" XDG_DATA_HOME="$H2/.local/share" "$ROOT/scripts/pkg-explicit.sh" | grep -q 'webapp-whatsapp' \
    && HOME="$H2" XDG_DATA_HOME="$H2/.local/share" "$ROOT/scripts/pkg-detail.sh" webapp-whatsapp | grep -q '"desktop": \["whatsapp"\]' \
    && HOME="$H2" XDG_DATA_HOME="$H2/.local/share" "$ROOT/scripts/pkg-mutate.sh" remove webapp-whatsapp \
    && row | grep -q '"installed": false'; then
    ok "the App Store installs and removes a web app without pacman"
else
    err "web apps in the App Store: $(row)"
fi
if HOME="$H2" "$ROOT/scripts/pkg-mutate.sh" install webapp-nope 2>/dev/null; then err "an unknown web app was accepted"; else ok "an unknown web app is refused"; fi
rm -rf "$H2"

if [ -e "$ROOT/stow/xdg/.local/share/applications/battlenet.desktop" ]; then
    err "Battle.net must not ship in the desktop for every install"
else
    ok "an unticked Battle.net is not a launcher entry"
fi

if [ "$FAIL" -ne 0 ]; then
    exit 1
fi
printf 'test-source-offer: ok\n'
