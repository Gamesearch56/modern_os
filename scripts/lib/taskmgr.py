"""Samples for the Taskmanager (Services/TaskManagerStats).

    taskmgr.py [SECONDS]   one JSON line now and then every SECONDS
                           (default 1) until the shell stops it
    taskmgr.py --once      one line from two samples 0.5 s apart (tests)

Each line holds everything hw_live.py reports (clock, temperatures,
video memory, RAM, swap, disk and network rates, load) and:

    cpu         CPU use of the whole machine, 0–100
    cores       logical CPUs
    gpu         GPU use 0–100 (averaged since the last sample), -1 when
                the driver does not say
    diskUsed    diskTotal (bytes) of the file system holding /
    procs       [[pid, ppid, cpu, memBytes, ioBytesPerSecond, name, gpu, mine], …]
                every process but kernel threads; mine is 1 for this
                user's (others: root daemons, a sudo build started from
                a terminal, whose disk and GPU use cannot be read); cpu is the share of the
                whole machine (all cores = 100), like the CPU figure;
                mem is its private memory (RssAnon), not RSS, which
                counts shared pages once per process;
                gpu is its graphics + compute engine time 0–100 (or a
                busier video/copy engine) from the DRM client
                stats in /proc/PID/fdinfo (amdgpu, i915, xe, nouveau …)
    gpuProcs    true when the driver reports GPU use per process at all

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


def gpu_busy(sysfs_only=False):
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
    if sysfs_only:
        return None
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


# The kernel keeps 15 characters of a program's name ("fossilize_repla").
# Such a name is completed from the command line, once per process.
COMM_MAX = 15
_full = {}


def full_name(base, pid, comm):
    if len(comm) < COMM_MAX:
        return comm
    key = (pid, comm)
    if key not in _full:
        argv0 = hw_live.read(os.path.join(base, "cmdline")).split("\0", 1)[0]
        name = os.path.basename(argv0.split(" ", 1)[0]) if argv0 else ""
        _full[key] = name if len(name) > len(comm) and name.startswith(comm) else comm
        if len(_full) > 4096:
            _full.clear()
    return _full.get(key, comm)


def processes(uid):
    """{pid: (ppid, ticks, mem, io bytes, name, mine)} for every process
    but kernel threads. mine: this user's. Another user's (a sudo build,
    pkexec) is listed too, so what a terminal started as root still counts
    for that terminal; its disk and GPU use are not readable."""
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
        private = None
        for line in status.splitlines():
            if line.startswith("Uid:"):
                owner = (line.split()[1:2] or [""])[0]
            elif line.startswith("RssAnon:"):
                parts = line.split()
                if len(parts) > 1 and parts[1].isdigit():
                    private = int(parts[1]) * 1024
        mine = owner == str(uid)
        st = parse_stat(hw_live.read(os.path.join(base, "stat")))
        if not st or not owner:
            continue
        # Kernel threads (kthreadd and its children) are no program.
        if int(n) == 2 or st[1] == 2:
            continue
        io = 0
        for line in hw_live.read(os.path.join(base, "io")).splitlines():
            k, _, v = line.partition(":")
            if k in ("read_bytes", "write_bytes") and v.strip().isdigit():
                io += int(v)
        # Memory is what the process holds for itself (RssAnon). Plain RSS
        # also counts libraries and shared buffers in every process that
        # maps them, so a browser's twenty processes added up to several
        # times what it really uses.
        out[int(n)] = (st[1], st[2], private if private is not None else st[3], io, full_name(base, int(n), st[0]), mine)
    return out


def drm_fds(pid):
    """fd numbers of a process that are open on a GPU (/dev/dri/…)."""
    out = []
    base = os.path.join(PROC, str(pid), "fd")
    try:
        names = os.listdir(base)
    except OSError:
        return out
    for n in names:
        try:
            if os.readlink(os.path.join(base, n)).startswith("/dev/dri/"):
                out.append(n)
        except OSError:
            continue
    return out


def drm_clients(pid, fds):
    """{(device, client id): busy ns of its busiest engine} for a process.
    A client opened once and shared by fds or children is one key, so it
    is counted once (the first process that holds it)."""
    out = {}
    for fd in fds:
        text = hw_live.read(os.path.join(PROC, str(pid), "fdinfo", fd))
        dev = cid = ""
        engines = {}
        for line in text.splitlines():
            k, _, v = line.partition(":")
            v = v.strip()
            if k == "drm-pdev":
                dev = v
            elif k == "drm-client-id":
                cid = v
            elif k.startswith("drm-engine-") and v.endswith("ns"):
                try:
                    engines[k[11:]] = int(v.split()[0])
                except ValueError:
                    pass
        if cid and engines:
            out[(dev, cid)] = engines
    return out


# Engines that run on the shader array: what the driver's "GPU busy" counts.
# A game's async compute (DXVK, vkd3d) runs beside its graphics queue, so
# only the busiest engine left most of a game's GPU use out.
SHADER = ("gfx", "compute", "render", "ccs", "rcs")


def client_busy(engines, old):
    """Busy ns of one client in the interval: its shader engines added up,
    or its busiest other engine (video, copy) if that is more."""
    shader = other = 0
    for e, ns in engines.items():
        d = max(0, ns - old.get(e, ns))
        if e.split("-")[0].rstrip("0123456789") in SHADER:
            shader += d
        else:
            other = max(other, d)
    return max(shader, other)


class Sampler:
    def __init__(self, uid=None):
        self.uid = os.getuid() if uid is None else uid
        self.disk = hw_live.root_disk()
        self.prev_hw = None
        self.prev_cpu = None
        self.prev_procs = {}
        self.last = None
        self.fd_cache = {}
        self.gpu_prev = {}
        self.round = 0
        # The driver's busy figure is a snapshot; readings taken between
        # samples (watch) are averaged so it matches the per-app rates.
        self.busy_seen = []

    def watch(self, seconds):
        """Wait until the next sample, reading the GPU busy figure meanwhile."""
        steps = max(1, int(seconds / 0.25))
        for _ in range(steps):
            time.sleep(seconds / steps)
            # A file read; nvidia-smi is a program, so it is asked once a sample.
            self.busy_seen.append(gpu_busy(sysfs_only=True))

    def gpu_use(self, procs, dt):
        """({pid: busy %}, any client seen). Which fds are GPU fds is
        looked up again every few rounds and for new processes only, so a
        browser with hundreds of fds is not walked every second."""
        self.round += 1
        fresh = self.round % 5 == 1
        cache = {}
        for pid in procs:
            if not procs[pid][5]:
                cache[pid] = []
                continue
            cache[pid] = drm_fds(pid) if (fresh or pid not in self.fd_cache) else self.fd_cache[pid]
        self.fd_cache = cache
        now, owner, use = {}, {}, {}
        for pid in sorted(procs):
            for key, engines in drm_clients(pid, cache[pid]).items():
                if key in now:
                    continue
                now[key] = engines
                owner[key] = pid
        for key, engines in now.items():
            old = self.gpu_prev.get(key)
            if not old:
                continue
            pct = min(100.0, 100.0 * client_busy(engines, old) / (dt * 1e9))
            pid = owner[key]
            use[pid] = round(min(100.0, use.get(pid, 0.0) + pct), 1)
        self.gpu_prev = now
        return use, bool(now)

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
        gpu, any_gpu = self.gpu_use(procs, dt)
        rows = []
        for pid, (ppid, ticks, rss, io, name, mine) in sorted(procs.items()):
            old = self.prev_procs.get(pid) if self.last is not None else None
            # A reused pid (different parent) starts over instead of a jump.
            if old and old[0] == ppid:
                pcpu = max(0.0, 100.0 * (ticks - old[1]) / (dt * HZ * cores))
                pio = max(0, round((io - old[3]) / dt))
            else:
                pcpu, pio = 0.0, 0
            rows.append([pid, ppid, round(min(100.0, pcpu), 1), rss, pio, name, gpu.get(pid, 0.0), 1 if mine else 0])
        self.prev_procs = procs
        self.last = now
        used, size = disk_usage()
        now_busy = gpu_busy()
        seen = [v for v in self.busy_seen + [now_busy] if v is not None and v >= 0]
        self.busy_seen = []
        busy_avg = round(sum(seen) / len(seen)) if seen else now_busy
        hw.update({"cpu": round(max(0.0, min(100.0, cpu)), 1), "cores": cores, "gpu": busy_avg,
                   "gpuProcs": any_gpu,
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
        s.watch(every)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
