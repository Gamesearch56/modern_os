#!/usr/bin/env bash
# Proton builds on this computer as one JSON array (lib/proton_list.py),
# for the Proton choice under Settings → Gaming.
set -euo pipefail
exec python3 -I "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/proton_list.py"
