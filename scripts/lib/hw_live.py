"""Live hardware values for Settings → Overview (Services/SystemLive).

    hw_live.py [SECONDS]    one JSON line every SECONDS (default 2) until
                            stdin closes or the shell stops it
    hw_live.py --once       two samples one second apart, one line (tests)

    cpuMHz      average current clock of all cores
    cpuTemp     CPU package temperature (°C), gpuTemp the GPU's
    vramUsed    vramTotal (bytes, AMD), gpuPower (W) where the driver says
    ramUsed     ramTotal, swapUsed, swapTotal (bytes)
    diskRead    diskWrite (bytes/s) of the disk holding /
    disks       { nvme0n1: { read, write }, … } every whole disk (bytes/s)
    netDown     netUp (bytes/s), every interface but loopback
    load        1-minute load average

Each value read on its own: a sensor that answers with an error (some
DDR5 and board sensors do) is skipped instead of losing all the rest.
"""
import json
import os
import re
import sys
import time

SYS = os.environ.get("MODERN_HW_SYS", "/sys")
PROC = os.environ.get("MODERN_HW_PROC", "/proc")


def read(p, default=""):
    try:
        with open(p, encoding="utf-8", errors="replace") as f:
            return f.read().strip()
    except OSError:
        return default


def num(p):
    v = read(p)
    try:
        return int(v)
    except ValueError:
        return None


def temps():
    """CPU and GPU temperature from hwmon, best sensor of each kind."""
    cpu_rank, cpu, gpu = 99, 0, 0
    base = os.path.join(SYS, "class/hwmon")
    try:
        mons = sorted(os.listdir(base))
    except OSError:
        mons = []
    for mon in mons:
        d = os.path.join(base, mon)
        name = read(os.path.join(d, "name"))
        rank = {"k10temp": 0, "zenpower": 0, "coretemp": 0, "cpu_thermal": 1, "acpitz": 2}.get(name)
        is_gpu = name in ("amdgpu", "nouveau", "i915", "xe")
        if rank is None and not is_gpu:
            continue
        best = 0
        try:
            files = sorted(f for f in os.listdir(d) if re.fullmatch(r"temp\d+_input", f))
        except OSError:
            files = []
        for f in files:
            v = num(os.path.join(d, f))
            label = read(os.path.join(d, f.replace("_input", "_label")))
            if v is None or not 0 < v / 1000 < 125:
                continue
            # k10temp: Tctl is the package; amdgpu: edge is the board sensor.
            if label in ("Tctl", "Package id 0", "edge") or not best:
                best = v / 1000
        if not best:
            continue
        if is_gpu:
            gpu = gpu or best
        elif rank < cpu_rank:
            cpu_rank, cpu = rank, best
    return round(cpu), round(gpu)


def gpu_mem_power():
    used = total = power = 0
    drm = os.path.join(SYS, "class/drm")
    try:
        cards = sorted(n for n in os.listdir(drm) if re.fullmatch(r"card\d+", n))
    except OSError:
        cards = []
    for card in cards:
        dev = os.path.join(drm, card, "device")
        t = num(os.path.join(dev, "mem_info_vram_total"))
        if not t:
            continue
        total = t
        used = num(os.path.join(dev, "mem_info_vram_used")) or 0
        hw = os.path.join(dev, "hwmon")
        try:
            for m in os.listdir(hw):
                p = num(os.path.join(hw, m, "power1_average")) or num(os.path.join(hw, m, "power1_input"))
                if p:
                    power = round(p / 1e6)
        except OSError:
            pass
        break
    return used, total, power


def memory():
    m = {}
    for line in read(os.path.join(PROC, "meminfo")).splitlines():
        k, _, v = line.partition(":")
        parts = v.split()
        if parts and parts[0].isdigit():
            m[k] = int(parts[0]) * 1024
    total = m.get("MemTotal", 0)
    return (total - m.get("MemAvailable", total), total,
            m.get("SwapTotal", 0) - m.get("SwapFree", 0), m.get("SwapTotal", 0))


def cpu_mhz():
    vals = []
    for line in read(os.path.join(PROC, "cpuinfo")).splitlines():
        if line.startswith("cpu MHz"):
            try:
                vals.append(float(line.split(":")[1]))
            except (IndexError, ValueError):
                pass
    return round(sum(vals) / len(vals)) if vals else 0


def root_disk():
    """The whole disk / lives on (nvme0n1, sda), from /proc/mounts."""
    src = ""
    for line in read(os.path.join(PROC, "mounts")).splitlines():
        parts = line.split()
        if len(parts) > 1 and parts[1] == "/":
            src = parts[0]
    dev = os.path.basename(os.path.realpath(src)) if src.startswith("/dev/") else ""
    if not dev:
        return ""
    # A partition's sysfs entry sits inside its disk's directory.
    link = os.path.realpath(os.path.join(SYS, "class/block", dev))
    if os.path.exists(os.path.join(link, "partition")):
        return os.path.basename(os.path.dirname(link))
    # dm-crypt / LVM: follow the first slave down to the disk.
    slaves = os.path.join(link, "slaves")
    try:
        s = sorted(os.listdir(slaves))
        if s:
            l2 = os.path.realpath(os.path.join(SYS, "class/block", s[0]))
            return os.path.basename(os.path.dirname(l2)) if os.path.exists(os.path.join(l2, "partition")) \
                else s[0]
    except OSError:
        pass
    return dev


def disk_bytes(disk):
    for line in read(os.path.join(PROC, "diskstats")).splitlines():
        p = line.split()
        if len(p) > 9 and p[2] == disk:
            return int(p[5]) * 512, int(p[9]) * 512
    return 0, 0


def all_disks():
    """{name: (read, written)} in bytes for every whole disk (no
    partitions, loop, zram or device-mapper), from /proc/diskstats."""
    out = {}
    for line in read(os.path.join(PROC, "diskstats")).splitlines():
        p = line.split()
        if len(p) < 10:
            continue
        name = p[2]
        if name.startswith(("loop", "ram", "zram", "dm-", "md", "sr", "fd")):
            continue
        if re.fullmatch(r"(nvme\d+n\d+p\d+|mmcblk\d+p\d+|[shv]d[a-z]+\d+)", name):
            continue
        out[name] = (int(p[5]) * 512, int(p[9]) * 512)
    return out


def net_bytes():
    rx = tx = 0
    for line in read(os.path.join(PROC, "net/dev")).splitlines()[2:]:
        name, _, rest = line.partition(":")
        p = rest.split()
        if name.strip() == "lo" or len(p) < 9:
            continue
        rx += int(p[0])
        tx += int(p[8])
    return rx, tx


def sample(prev, dt, disk):
    r, w = disk_bytes(disk)
    rx, tx = net_bytes()
    now = {"r": r, "w": w, "rx": rx, "tx": tx}
    for name, (dr, dw) in all_disks().items():
        now["r:" + name], now["w:" + name] = dr, dw
    rate = (lambda k: max(0, round((now[k] - prev.get(k, now[k])) / dt))) if prev else (lambda k: 0)
    ct, gt = temps()
    vu, vt, gp = gpu_mem_power()
    ru, rt, su, st = memory()
    load = read(os.path.join(PROC, "loadavg")).split()
    out = {
        "cpuMHz": cpu_mhz(), "cpuTemp": ct, "gpuTemp": gt, "gpuPower": gp,
        "vramUsed": vu, "vramTotal": vt, "ramUsed": ru, "ramTotal": rt,
        "swapUsed": su, "swapTotal": st,
        "diskRead": rate("r"), "diskWrite": rate("w"),
        "netDown": rate("rx"), "netUp": rate("tx"),
        "load": float(load[0]) if load else 0.0,
        "disks": {k[2:]: {"read": rate(k), "write": rate("w:" + k[2:])}
                  for k in now if k.startswith("r:")},
    }
    return out, now


def main(argv):
    disk = root_disk()
    if argv[:1] == ["--once"]:
        _, prev = sample(None, 1, disk)
        time.sleep(1)
        print(json.dumps(sample(prev, 1, disk)[0]))
        return 0
    try:
        every = max(0.5, float(argv[0])) if argv else 2.0
    except ValueError:
        every = 2.0
    prev, last = None, time.monotonic()
    while True:
        now = time.monotonic()
        out, prev = sample(prev, max(0.1, now - last), disk)
        last = now
        try:
            print(json.dumps(out), flush=True)
        except BrokenPipeError:
            return 0
        time.sleep(every)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
