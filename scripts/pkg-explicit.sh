#!/usr/bin/env bash
# Explicitly installed package names (pacman -Qqe). JSON string array.
set -euo pipefail

PACMAN="/usr/bin/pacman"
names="$(LC_ALL=C "$PACMAN" -Qqe 2>/dev/null || true)"
# Installed web apps (webapp-*) come first: they are apps, never system.
web="$(python3 "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/webapp_pkgs.py" installed 2>/dev/null || printf '[]')"
printf '%s\n' "$names" | WEB="$web" python3 -c 'import json,os,sys; print(json.dumps(json.loads(os.environ["WEB"] or "[]") + [l.strip() for l in sys.stdin if l.strip()][:400], ensure_ascii=False))'
