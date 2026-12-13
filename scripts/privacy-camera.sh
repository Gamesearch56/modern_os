#!/usr/bin/env bash
# Which programs have a camera open (/dev/video*), as one JSON array of
# names. Browsers and many apps open the camera directly, not through
# PipeWire, so the privacy dot needs this too. Only this user's processes
# are readable, which are the ones that matter. PipeWire and WirePlumber
# hold cameras for other apps; those apps show up through PipeWire.
set -euo pipefail

exec python3 -I - <<'PY'
import json, os
seen = []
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
    if name in ("pipewire", "wireplumber") or name in seen:
        continue
    seen.append(name)
print(json.dumps(seen))
PY
