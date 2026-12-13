#!/usr/bin/env bash
# Installed cursor themes for Settings → Design, one JSON line each with
# preview pictures (scripts/lib/cursor_preview.py; cached in
# $XDG_CACHE_HOME/modern/cursors). User folders win over system ones.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
cache="${XDG_CACHE_HOME:-$HOME/.cache}/modern/cursors"
mkdir -p "$cache"
exec python3 -I "$here/lib/cursor_preview.py" "$cache" \
    "$HOME/.icons" "$data/icons" /usr/local/share/icons /usr/share/icons
