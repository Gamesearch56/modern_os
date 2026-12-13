#!/usr/bin/env bash
# Printers for Settings → Printers and the print dialogs in Files, the
# image viewer and the text editor. The work is in lib/printers.py; see
# its header for the subcommands. Every answer is one JSON line.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 -I "$HERE/lib/printers.py" "$@"
