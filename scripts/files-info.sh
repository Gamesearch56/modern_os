#!/usr/bin/env bash
# Facts for the Properties dialog and the "Open with" menu (read only).
set -euo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$dir/lib/files_info.py" "$@"
