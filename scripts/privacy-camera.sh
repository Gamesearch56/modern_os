#!/usr/bin/env bash
# Which programs have a camera open (/dev/video*), as one JSON array of
# { "name", "pids" } (the pids lead a click in the privacy panel to the
# program's window). Browsers and many apps open the camera directly, not through
# PipeWire, so the privacy dot needs this too. Only this user's processes
# are readable, which are the ones that matter. PipeWire and WirePlumber
# hold cameras for other apps; those apps show up through PipeWire.
set -euo pipefail

exec python3 -I - <<'PY'
import json, os
seen = []
pids = {}
for pid in os.listdir("/proc"):
    if not pid.isdigit():
        continue
    fd_dir = "/proc/%s/fd" % pid
    try:
        fds = os.listdir(fd_dir)
    except OSError:
        continue
    hit = False
    for fd in fds:
        try:
            if os.readlink(os.path.join(fd_dir, fd)).startswith("/dev/video"):
                hit = True
                break
        except OSError:
            continue
    if not hit:
        continue
    try:
        with open("/proc/%s/comm" % pid) as f:
            name = f.read().strip()
    except OSError:
        continue
    if name in ("pipewire", "wireplumber"):
        continue
    if name not in seen:
        seen.append(name)
    pids.setdefault(name, []).append(int(pid))
print(json.dumps([{"name": n, "pids": pids[n]} for n in seen]))
PY
