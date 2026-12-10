#!/usr/bin/env bash
# Phone Connect over KDE Connect: see scripts/lib/phone.py for the
# commands. Exits 3 with {"missing": true} when KDE Connect is not
# installed.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if ! command -v kdeconnect-cli >/dev/null 2>&1; then
    echo '{"missing":true}'
    exit 3
fi
exec python3 -I "$here/lib/phone.py" "$@"
