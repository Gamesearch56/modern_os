#!/usr/bin/env bash
# For each process id given, that process and its parents up to init, as
# one JSON list of lists ([[pid, ppid, …], …]). The privacy panel uses it
# to find the window of the app behind a microphone, camera or screen
# stream: the stream often comes from a helper under the app's main
# process (Discord's voice engine, a browser's audio service).
set -euo pipefail

exec python3 -I - "$@" <<'PY'
import json, sys

def parent(pid):
    try:
        with open("/proc/%d/stat" % pid) as f:
            stat = f.read()
    except OSError:
        return 0
    # The name in brackets may hold spaces and brackets of its own.
    rest = stat[stat.rfind(")") + 2:].split()
    try:
        return int(rest[1])
    except (IndexError, ValueError):
        return 0

chains = []
for arg in sys.argv[1:]:
    try:
        pid = int(arg)
    except ValueError:
        continue
    chain = []
    while pid > 1 and pid not in chain and len(chain) < 64:
        chain.append(pid)
        pid = parent(pid)
    if chain:
        chains.append(chain)
print(json.dumps(chains))
PY
