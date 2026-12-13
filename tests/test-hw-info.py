#!/usr/bin/env python3
"""Settings → Overview's hardware readers.

scripts/lib/hw_info.py against a fake /sys, /proc, udev dump and stub
lsblk/findmnt/hyprctl: RAM type and speed from the DMI table, the disk
kinds, the system disk, displays. scripts/lib/hw_live.py against a fake
/sys and /proc: a sensor that errors does not cost the others, disk and
network rates come from the counters. The control panel's own reader
(SystemStats) gets the same broken sensor.
"""
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
INFO = os.path.join(ROOT, "scripts/lib/hw_info.py")
LIVE = os.path.join(ROOT, "scripts/lib/hw_live.py")
fails = []


def check(name, cond, got=None):
    if not cond:
        fails.append(name + ("" if got is None else ": got %r" % (got,)))


def put(base, rel, text):
    p = os.path.join(base, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as f:
        f.write(text)


def stub(bindir, name, out):
    p = os.path.join(bindir, name)
    with open(p, "w") as f:
        f.write("#!/bin/sh\ncat <<'X'\n%s\nX\n" % out)
    os.chmod(p, 0o755)


with tempfile.TemporaryDirectory() as t:
    r = os.path.join(t, "root")
    b = os.path.join(t, "bin")
    os.makedirs(b)
    put(r, "proc/cpuinfo", "processor\t: 0\nmodel name\t: AMD Ryzen 7 7800X3D 8-Core Processor\n"
        "physical id\t: 0\ncore id\t: 0\ncpu cores\t: 8\n\nprocessor\t: 1\n"
        "model name\t: AMD Ryzen 7 7800X3D 8-Core Processor\nphysical id\t: 0\ncore id\t: 0\ncpu cores\t: 8\n")
    put(r, "sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq", "5050000\n")
    put(r, "proc/meminfo", "MemTotal:       32000000 kB\n")
    put(r, "run/udev-dmi.txt", "\n".join([
        "MEMORY_ARRAY_NUM_DEVICES=4",
        "MEMORY_DEVICE_0_PRESENT=0", "MEMORY_DEVICE_0_LOCATOR=DIMM 0",
        "MEMORY_DEVICE_1_SIZE=17179869184", "MEMORY_DEVICE_1_TYPE=DDR5", "MEMORY_DEVICE_1_SPEED_MTS=6000",
        "MEMORY_DEVICE_1_CONFIGURED_SPEED_MTS=4800", "MEMORY_DEVICE_1_PART_NUMBER=F5-6000J3038F16G   ",
        "MEMORY_DEVICE_1_LOCATOR=DIMM 1", "MEMORY_DEVICE_1_MANUFACTURER=G Skill Intl", "MEMORY_DEVICE_1_FORM_FACTOR=DIMM",
        "MEMORY_DEVICE_2_PRESENT=0", "MEMORY_DEVICE_2_LOCATOR=DIMM 2",
        "MEMORY_DEVICE_3_SIZE=17179869184", "MEMORY_DEVICE_3_TYPE=DDR5", "MEMORY_DEVICE_3_SPEED_MTS=6000",
        "MEMORY_DEVICE_3_CONFIGURED_SPEED_MTS=4800", "MEMORY_DEVICE_3_PART_NUMBER=F5-6000J3038F16G",
        "MEMORY_DEVICE_3_LOCATOR=DIMM 3", ""]))
    put(r, "sys/class/dmi/id/board_name", "X670E\n")
    put(r, "sys/class/dmi/id/board_vendor", "Micro-Star International Co., Ltd.\n")
    put(r, "sys/class/dmi/id/bios_version", "1.21\n")
    # lsblk answers both the -J listing and the PKNAME lookup.
    with open(os.path.join(b, "lsblk"), "w") as f:
        f.write("#!/bin/sh\ncase \"$*\" in *NAME,TYPE*) printf 'root crypt\\nnvme0n1p2 part\\nnvme0n1 disk\\n' ;; *) cat <<'X'\n%s\nX\n;; esac\n" % json.dumps(
            {"blockdevices": [
                {"name": "sda", "model": "WDC  WD40EZAZ", "size": 4000787030016, "rota": True,
                 "tran": "sata", "type": "disk"},
                {"name": "nvme0n1", "model": "Samsung SSD 990 PRO 2TB", "size": 2000398934016, "rota": False,
                 "tran": "nvme", "type": "disk"},
                {"name": "sdb", "model": "Card Reader", "size": 0, "rota": False, "tran": "usb", "type": "disk"},
                {"name": "sdc", "model": "SanDisk", "size": 64000000000, "rota": False, "tran": "usb",
                 "type": "disk"},
                {"name": "zram0", "model": None, "size": 8000000000, "rota": False, "tran": None, "type": "disk"}]}))
    os.chmod(os.path.join(b, "lsblk"), 0o755)
    # Links: NVMe on PCIe 4.0 x4, sda on SATA port ata3 at 6 Gbit/s,
    # sdc behind a 10 Gbit/s USB port.
    put(r, "sys/class/nvme/nvme0/device/current_link_speed", "16.0 GT/s PCIe\n")
    put(r, "sys/class/nvme/nvme0/device/current_link_width", "4\n")
    put(r, "sys/class/nvme/nvme0/device/subsystem_vendor", "0x144d\n")
    put(r, "sys/devices/pci0/usb2/2-1/manufacturer", "SanDisk\n")
    put(r, "sys/devices/pci0/ata3/host2/target2:0:0/2:0:0:0/block/sda/size", "1\n")
    put(r, "sys/class/ata_link/link3/sata_spd", "6.0 Gbps\n")
    put(r, "sys/devices/pci0/usb2/2-1/speed", "10000\n")
    put(r, "sys/devices/pci0/usb2/2-1/version", " 3.20\n")
    put(r, "sys/devices/pci0/usb2/2-1/2-1:1.0/host5/target5:0:0/5:0:0:0/block/sdc/size", "1\n")
    os.makedirs(os.path.join(r, "sys/block"), exist_ok=True)
    os.symlink("../devices/pci0/ata3/host2/target2:0:0/2:0:0:0/block/sda", os.path.join(r, "sys/block/sda"))
    os.symlink("../devices/pci0/usb2/2-1/2-1:1.0/host5/target5:0:0/5:0:0:0/block/sdc",
               os.path.join(r, "sys/block/sdc"))
    stub(b, "findmnt", "/dev/nvme0n1p2[/@]")
    stub(b, "hyprctl", json.dumps([{"name": "DP-1", "make": "LG", "model": "27GP850", "width": 2560,
                                    "height": 1440, "refreshRate": 164.999, "scale": 1.25}]))
    env = dict(os.environ, PATH=b + ":" + os.environ.get("PATH", ""))
    out = subprocess.run([sys.executable, INFO, "--root", r], capture_output=True, text=True, env=env)
    check("hw_info runs", out.returncode == 0, out.stderr)
    d = json.loads(out.stdout or "{}")
    cpu, mem = d.get("cpu", {}), d.get("memory", {})
    check("cpu model", cpu.get("model") == "AMD Ryzen 7 7800X3D 8-Core Processor", cpu)
    check("cpu max clock", cpu.get("maxMHz") == 5050, cpu)
    check("ram type", mem.get("type") == "DDR5", mem)
    check("ram speeds", (mem.get("speedMTs"), mem.get("configuredMTs")) == (6000, 4800), mem)
    check("ram slots", (mem.get("slotsUsed"), mem.get("slots")) == (2, 4), mem)
    check("ram total from modules", mem.get("totalBytes") == 2 * 17179869184, mem)
    check("ram part trimmed", mem.get("modules", [{}])[0].get("part") == "F5-6000J3038F16G", mem)
    disks = d.get("disks", [])
    check("disk order and kinds", [(x["name"], x["kind"]) for x in disks]
          == [("nvme0n1", "nvme"), ("sda", "hdd"), ("sdc", "usb")], disks)
    check("disk links", [(x["bus"], x["maxBytes"]) for x in disks] == [
        ("PCIe 4.0 \u00d74", 7876000000), ("SATA 6 Gbit/s", 600000000), ("USB 10 Gbit/s", 1212121212)],
        [(x["bus"], x["maxBytes"]) for x in disks])
    check("brands", ([x["brand"] for x in disks], mem.get("brand"), d.get("board", {}).get("brand"))
          == (["Samsung", "Western Digital", "SanDisk"], "G.Skill", "MSI"),
          ([x["brand"] for x in disks], mem.get("brand"), d.get("board", {}).get("brand")))
    check("system disk", [x["name"] for x in disks if x["system"]] == ["nvme0n1"], disks)
    check("disk model spaces", disks[1]["model"] == "WDC WD40EZAZ" if len(disks) > 1 else False, disks)
    mon = (d.get("displays") or [{}])[0]
    check("display", (mon.get("model"), mon.get("refresh"), mon.get("width")) == ("LG 27GP850", 165, 2560), mon)

    # hw_live: a hwmon temp file that is a directory (read error) beside good ones.
    s, p = os.path.join(t, "sys"), os.path.join(t, "proc")
    put(s, "class/hwmon/hwmon0/name", "nvme\n")
    put(s, "class/hwmon/hwmon0/temp1_input", "41000\n")
    put(s, "class/hwmon/hwmon1/name", "k10temp\n")
    os.makedirs(os.path.join(s, "class/hwmon/hwmon1/temp2_input"))
    put(s, "class/hwmon/hwmon1/temp1_input", "62500\n")
    put(s, "class/hwmon/hwmon1/temp1_label", "Tctl\n")
    put(s, "class/hwmon/hwmon1/temp3_input", "48000\n")
    put(s, "class/hwmon/hwmon2/name", "amdgpu\n")
    put(s, "class/hwmon/hwmon2/temp1_input", "55000\n")
    put(s, "class/hwmon/hwmon2/temp1_label", "edge\n")
    put(s, "class/drm/card1/device/mem_info_vram_total", str(16 << 30))
    put(s, "class/drm/card1/device/mem_info_vram_used", str(2 << 30))
    put(s, "class/drm/card1/device/hwmon/hwmon2/power1_average", "87000000\n")
    put(p, "meminfo", "MemTotal: 1000 kB\nMemAvailable: 400 kB\nSwapTotal: 100 kB\nSwapFree: 100 kB\n")
    put(p, "cpuinfo", "cpu MHz\t\t: 3000.0\ncpu MHz\t\t: 5000.0\n")
    put(p, "loadavg", "1.50 1.00 0.50 1/100 1\n")
    put(p, "mounts", "/dev/nvme0n1p2 / btrfs rw 0 0\n")
    os.makedirs(os.path.join(s, "block/nvme0n1/nvme0n1p2"))
    put(s, "block/nvme0n1/nvme0n1p2/partition", "2\n")
    os.makedirs(os.path.join(s, "class/block"))
    os.symlink(os.path.join(s, "block/nvme0n1/nvme0n1p2"), os.path.join(s, "class/block/nvme0n1p2"))
    put(p, "diskstats", " 259 0 nvme0n1 10 0 2048 0 5 0 4096 0 0 0 0\n")
    put(p, "net/dev", "h1\nh2\n    lo: 999 0 0 0 0 0 0 0 999 0\n  eth0: 1000 0 0 0 0 0 0 0 500 0\n")
    sys.path.insert(0, os.path.dirname(LIVE))
    os.environ["MODERN_HW_SYS"], os.environ["MODERN_HW_PROC"] = s, p
    import importlib
    import hw_live
    importlib.reload(hw_live)
    disk = hw_live.root_disk()
    check("live root disk", disk == "nvme0n1", disk)
    first, prev = hw_live.sample(None, 1, disk)
    check("live first rates zero", first["diskRead"] == 0 and first["netDown"] == 0, first)
    check("live temps skip broken file", (first["cpuTemp"], first["gpuTemp"]) == (62, 55), first)
    check("live vram and power", (first["vramUsed"], first["gpuPower"]) == (2 << 30, 87), first)
    check("live ram", (first["ramUsed"], first["ramTotal"]) == (600 * 1024, 1000 * 1024), first)
    check("live clock and load", (first["cpuMHz"], first["load"]) == (4000, 1.5), first)
    put(p, "diskstats", " 259 0 nvme0n1 20 0 4096 0 9 0 8192 0 0 0 0\n")
    put(p, "net/dev", "h1\nh2\n    lo: 5000 0 0 0 0 0 0 0 5000 0\n  eth0: 3000 0 0 0 0 0 0 0 1500 0\n")
    second, _ = hw_live.sample(prev, 2, disk)
    check("live disk rates", (second["diskRead"], second["diskWrite"]) == (2048 * 512 // 2, 4096 * 512 // 2), second)
    check("live net rates skip lo", (second["netDown"], second["netUp"]) == (1000, 500), second)

# The control panel's reader (Services/SystemStats.qml): a sensor that
# errors on read must not turn the temperature into 0.
qml = open(os.path.join(ROOT, "stow/shell/.config/quickshell/modern/Services/SystemStats.qml")).read()
cmd = json.loads(qml.split("command: ", 1)[1].split("\n", 1)[0])[2]
with tempfile.TemporaryDirectory() as t:
    for i, (name, temp) in enumerate([("spd5118", None), ("k10temp", "46250"), ("nvme", "39000")]):
        put(t, "hwmon%d/name" % i, name + "\n")
        if temp:
            put(t, "hwmon%d/temp1_input" % i, temp + "\n")
        else:
            os.makedirs(os.path.join(t, "hwmon%d/temp1_input" % i))
    out = subprocess.run(["sh", "-c", cmd.replace("/sys/class/hwmon", t)], capture_output=True, text=True)
    lines = out.stdout.strip().splitlines()
    check("control panel temp survives a broken sensor", len(lines) >= 5 and lines[4] == "46", lines)

if fails:
    for f in fails:
        print("test-hw-info: FAIL " + f)
    sys.exit(1)
print("test-hw-info: ok")
