#!/usr/bin/env bash
# Proton builds for Settings → Gaming (scripts/proton-list.sh): Steam's
# own in every library folder, GE-Proton in compatibilitytools.d, the
# private GE-Proton, names from compatibilitytool.vdf, nothing without a
# proton script, and no duplicates through links.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
h="$tmp/home"
mk() { mkdir -p "$1"; printf '#!/bin/sh\n' >"$1/proton"; chmod +x "$1/proton"; }
steam="$h/.local/share/Steam"
mk "$steam/steamapps/common/Proton 9.0 (Beta)"
mk "$steam/steamapps/common/Proton - Experimental"
mkdir -p "$steam/steamapps/common/Proton 8.0"  # no proton script: not offered
mk "$tmp/games/steamapps/common/Proton 10.0"
printf '"libraryfolders"\n{\n "1"\n {\n  "path"  "%s"\n }\n}\n' "$tmp/games" >"$steam/steamapps/libraryfolders.vdf"
mk "$steam/compatibilitytools.d/GE-Proton10-25"
printf '"compatibilitytools" { "compat_tools" { "GE-Proton10-25" { "display_name" "GE-Proton10-25" } } }\n' \
    >"$steam/compatibilitytools.d/GE-Proton10-25/compatibilitytool.vdf"
mk "$h/.local/share/modern/proton/GE-Proton11-12-x86_64"
printf '1700000000 GE-Proton11-12\n' >"$h/.local/share/modern/proton/GE-Proton11-12-x86_64/version"
ln -s "$steam" "$h/.steam_link" && mkdir -p "$h/.steam" && ln -s "$steam" "$h/.steam/steam"

out="$(HOME="$h" STEAM_ROOT="" "$ROOT/scripts/proton-list.sh")"
if python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
names = [(e["kind"], e["name"]) for e in d]
assert names == [("steam", "Proton - Experimental"), ("steam", "Proton 10.0"), ("steam", "Proton 9.0 (Beta)"),
                 ("ge", "GE-Proton10-25"), ("modern", "GE-Proton11-12")], names
assert len({e["path"] for e in d}) == len(d)
PY
then
    echo "test-proton-list: ok Steam (all libraries), GE-Proton, private build; no doubles"
else
    echo "test-proton-list: FAIL $out" >&2
    exit 1
fi
