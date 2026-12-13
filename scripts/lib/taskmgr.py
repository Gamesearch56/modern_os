"""Samples for the Taskmanager (Services/TaskManagerStats).

    taskmgr.py [SECONDS]   one JSON line now and then every SECONDS
                           (default 1) until the shell stops it
    taskmgr.py --once      one line from two samples 0.5 s apart (tests)

Each line holds everything hw_live.py reports (clock, temperatures,
video memory, RAM, swap, disk and network rates, load) and:

    cpu         CPU use of the whole machine, 0–100
    cores       logical CPUs
    gpu         GPU use 0–100, -1 when the driver does not say
    diskUsed    diskTotal (bytes) of the file system holding /
    procs       [[pid, ppid, cpu, rssBytes, ioBytesPerSecond, name], …]
                every process of this user; cpu is the share of the
                whole machine (all cores = 100), like the CPU figure

Only reads /proc and /sys. Never signals or changes a process: ending
an app is Taskbar.close / kill-app.sh, which keep their own guards.
"""
import json
import os
import shutil
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hw_live  # noqa: E402

PROC = hw_live.PROC
SYS = hw_live.SYS
ROOTFS = os.environ.get("MODERN_HW_ROOTFS", "/")
HZ = os.sysconf("SC_CLK_TCK") if hasattr(os, "sysconf") else 100
PAGE = os.sysconf("SC_PAGE_SIZE") if hasattr(os, "sysconf") else 4096


def cpu_times():
    """(busy, total, logical cpus) from /proc/stat."""
    busy = total = 0
    cores = 0
    for line in hw_live.read(os.path.join(PROC, "stat")).splitlines():
        parts = line.split()
        if not parts:
            continue
        if parts[0] == "cpu":
            vals = [int(v) for v in parts[1:9] if v.isdigit()]
            total = sum(vals)
            idle = (vals[3] if len(vals) > 3 else 0) + (vals[4] if len(vals) > 4 else 0)
            busy = total - idle
        elif parts[0].startswith("cpu") and parts[0][3:].isdigit():
            cores += 1
    return busy, total, max(1, cores)


def gpu_busy():
    drm = os.path.join(SYS, "class/drm")
    try:
        cards = sorted(n for n in os.listdir(drm) if n.startswith("card") and n[4:].isdigit())
    except OSError:
        cards = []
    for card in cards:
        for rel in ("device/gpu_busy_percent", "gt/gt0/busy_percent"):
            v = hw_live.num(os.path.join(drm, card, rel))
            if v is not None:
                return max(0, min(100, v))
    if SYS == "/sys" and shutil.which("nvidia-smi"):
        try:
            out = subprocess.run(["nvidia-smi", "--query-gpu=utilization.gpu", "--format=csv,noheader,nounits"],
                                 capture_output=True, text=True, timeout=1).stdout.split()
            return max(0, min(100, int(out[0]))) if out else -1
        except (OSError, ValueError, subprocess.TimeoutExpired):
            return -1
    return -1


def disk_usage():
    try:
        st = os.statvfs(ROOTFS)
    except OSError:
        return 0, 0
    total = st.f_blocks * st.f_frsize
    return total - st.f_bfree * st.f_frsize, total


def parse_stat(text):
    """(name, ppid, cpu ticks, rss bytes) from /proc/PID/stat, or None.
    The name sits in parentheses and may hold spaces and ')' itself."""
    a, b = text.find("("), text.rfind(")")
    if a < 0 or b < a:
        return None
    rest = text[b + 2:].split()
    if len(rest) < 22:
        return None
    try:
        return text[a + 1:b], int(rest[1]), int(rest[11]) + int(rest[12]), int(rest[21]) * PAGE
    except ValueError:
        return None


def processes(uid):
    """{pid: (ppid, ticks, rss, io bytes, name)} for this user's processes."""
    out = {}
    try:
        names = os.listdir(PROC)
    except OSError:
        return out
    for n in names:
        if not n.isdigit():
            continue
        base = os.path.join(PROC, n)
        status = hw_live.read(os.path.join(base, "status"))
        owner = ""
        for line in status.splitlines():
            if line.startswith("Uid:"):
                owner = (line.split()[1:2] or [""])[0]
                break
        if owner != str(uid):
            continue
        st = parse_stat(hw_live.read(os.path.join(base, "stat")))
        if not st:
            continue
        io = 0
        for line in hw_live.read(os.path.join(base, "io")).splitlines():
            k, _, v = line.partition(":")
            if k in ("read_bytes", "write_bytes") and v.strip().isdigit():
                io += int(v)
        out[int(n)] = (st[1], st[2], st[3], io, st[0])
    return out


class Sampler:
    def __init__(self, uid=None):
        self.uid = os.getuid() if uid is None else uid
        self.disk = hw_live.root_disk()
        self.prev_hw = None
        self.prev_cpu = None
        self.prev_procs = {}
        self.last = None

    def sample(self):
        now = time.monotonic()
        dt = max(0.1, now - self.last) if self.last is not None else 1.0
        hw, self.prev_hw = hw_live.sample(self.prev_hw, dt, self.disk)
        busy, total, cores = cpu_times()
        cpu = 0.0
        if self.prev_cpu and total > self.prev_cpu[1]:
            cpu = 100.0 * (busy - self.prev_cpu[0]) / (total - self.prev_cpu[1])
        self.prev_cpu = (busy, total)
        procs = processes(self.uid)
        rows = []
        for pid, (ppid, ticks, rss, io, name) in sorted(procs.items()):
            old = self.prev_procs.get(pid) if self.last is not None else None
            # A reused pid (different parent) starts over instead of a jump.
            if old and old[0] == ppid:
                pcpu = max(0.0, 100.0 * (ticks - old[1]) / (dt * HZ * cores))
                pio = max(0, round((io - old[3]) / dt))
            else:
                pcpu, pio = 0.0, 0
            rows.append([pid, ppid, round(min(100.0, pcpu), 1), rss, pio, name])
        self.prev_procs = procs
        self.last = now
        used, size = disk_usage()
        hw.update({"cpu": round(max(0.0, min(100.0, cpu)), 1), "cores": cores, "gpu": gpu_busy(),
                   "diskUsed": used, "diskTotal": size, "procs": rows})
        return hw


def main(argv):
    s = Sampler()
    s.sample()
    time.sleep(0.5)
    if argv[:1] == ["--once"]:
        print(json.dumps(s.sample()))
        return 0
    try:
        every = max(0.5, float(argv[0])) if argv else 1.0
    except ValueError:
        every = 1.0
    while True:
        try:
            print(json.dumps(s.sample(), separators=(",", ":")), flush=True)
        except BrokenPipeError:
            return 0
        time.sleep(every)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
