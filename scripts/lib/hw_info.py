"""Hardware details for Settings → Overview (Services/Diagnostics).

    hw_info.py              one JSON object (below), no root needed
    hw_info.py --root DIR   read /sys, /proc and /run from DIR (tests)

    cpu       { model, cores, threads, maxMHz }
    gpus      [ { name, vendor, driver, vramBytes, primary } ]
    memory    { totalBytes, type, speedMTs, configuredMTs, formFactor,
                slots, slotsUsed, modules: [ { sizeBytes, type, speedMTs,
                manufacturer, part, locator } ] }
    board     { vendor, name, product, bios, biosDate }
    disks     [ { name, model, sizeBytes, kind: nvme|ssd|hdd|usb|virtual,
                system, bus, maxBytes } ]  (1 GB and up)
              bus: how it is connected right now ("PCIe 4.0 ×4", "SATA 6
              Gbit/s", "USB 10 Gbit/s"); maxBytes: what that connection
              carries at most per second, the ceiling for read and write.
              The drive's own rating is not reported by the hardware.
    displays  [ { name, model, width, height, refresh, scale } ]

RAM type and speed come from udev's DMI memory properties (systemd's
dmi_memory_id, the same table dmidecode reads, without root). Anything
the machine does not report is left out; the page shows what is there.
"""
import json
import os
import re
import subprocess
import sys

ROOT = "/"


def path(*parts):
    return os.path.join(ROOT, *[p.lstrip("/") for p in parts])


def read(p, default=""):
    try:
        with open(path(p), encoding="utf-8", errors="replace") as f:
            return f.read().strip()
    except OSError:
        return default


def run(argv, timeout=5):
    try:
        return subprocess.run(argv, capture_output=True, text=True, timeout=timeout,
                              env=dict(os.environ, LC_ALL="C")).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def cpu():
    text = read("/proc/cpuinfo")
    model = ""
    threads = 0
    cores = set()
    phys = core = None
    for line in text.splitlines():
        k, _, v = line.partition(":")
        k, v = k.strip(), v.strip()
        if k == "model name" and not model:
            model = re.sub(r"\s+", " ", v)
        elif k == "processor":
            threads += 1
        elif k == "physical id":
            phys = v
        elif k == "core id":
            core = v
            cores.add((phys, core))
    mhz = 0
    khz = read("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq")
    if khz.isdigit():
        mhz = int(khz) // 1000
    return {"model": model, "cores": len(cores) or threads, "threads": threads, "maxMHz": mhz}


VENDORS = {"0x1002": "AMD", "0x10de": "NVIDIA", "0x8086": "Intel"}


def gpus():
    out = []
    drm = path("/sys/class/drm")
    try:
        cards = sorted(n for n in os.listdir(drm) if re.fullmatch(r"card\d+", n))
    except OSError:
        cards = []
    for card in cards:
        dev = os.path.join("/sys/class/drm", card, "device")
        vendor = read(dev + "/vendor")
        try:
            driver = os.path.basename(os.readlink(path(dev, "driver")))
        except OSError:
            driver = ""
        vram = read(dev + "/mem_info_vram_total")
        out.append({
            "card": card,
            "vendor": VENDORS.get(vendor, ""),
            "driver": driver,
            "vramBytes": int(vram) if vram.isdigit() else 0,
            "primary": read(dev + "/boot_vga") == "1",
            "name": "",
        })
    out.sort(key=lambda g: not g["primary"])
    return out


def memory():
    props = {}
    text = run(["udevadm", "info", "--query=property", "--path=/sys/devices/virtual/dmi/id"]) if ROOT == "/" \
        else read("/run/udev-dmi.txt")
    for line in text.splitlines():
        k, _, v = line.partition("=")
        props[k.strip()] = v.strip()
    modules = []
    slots = int(props.get("MEMORY_ARRAY_NUM_DEVICES", "0") or 0)
    i = 0
    while "MEMORY_DEVICE_%d_LOCATOR" % i in props or "MEMORY_DEVICE_%d_SIZE" % i in props:
        g = lambda key: props.get("MEMORY_DEVICE_%d_%s" % (i, key), "")
        size = g("SIZE")
        if size.isdigit() and int(size) > 0 and g("PRESENT") != "0":
            modules.append({
                "sizeBytes": int(size),
                "type": g("TYPE"),
                "speedMTs": int(g("SPEED_MTS") or 0) if g("SPEED_MTS").isdigit() else 0,
                "configuredMTs": int(g("CONFIGURED_SPEED_MTS")) if g("CONFIGURED_SPEED_MTS").isdigit() else 0,
                "manufacturer": g("MANUFACTURER"),
                "part": g("PART_NUMBER"),
                "locator": g("LOCATOR"),
                "formFactor": g("FORM_FACTOR"),
            })
        i += 1
    slots = slots or i
    first = modules[0] if modules else {}
    total = sum(m["sizeBytes"] for m in modules)
    if not total:
        m = re.search(r"MemTotal:\s+(\d+)", read("/proc/meminfo"))
        total = int(m.group(1)) * 1024 if m else 0
    return {
        "totalBytes": total,
        "type": first.get("type", ""),
        "speedMTs": first.get("speedMTs", 0),
        "configuredMTs": first.get("configuredMTs", 0),
        "formFactor": first.get("formFactor", ""),
        "slots": slots,
        "slotsUsed": len(modules),
        "modules": modules,
    }


def board():
    d = "/sys/class/dmi/id/"
    return {
        "vendor": read(d + "board_vendor"),
        "name": read(d + "board_name"),
        "product": read(d + "product_name"),
        "bios": read(d + "bios_version"),
        "biosDate": read(d + "bios_date"),
    }


# Usable bytes per second per PCIe lane, by transfer rate (GT/s), after
# line coding (8b/10b up to 2.0, 128b/130b from 3.0, FLIT for 6.0).
PCIE = {2.5: ("1.0", 250e6), 5.0: ("2.0", 500e6), 8.0: ("3.0", 984.6e6),
        16.0: ("4.0", 1969e6), 32.0: ("5.0", 3938e6), 64.0: ("6.0", 7563e6)}


def first_num(text):
    m = re.search(r"(\d+(?:\.\d+)?)", text or "")
    return float(m.group(1)) if m else 0.0


def link(name, kind):
    """(bus, maxBytes) of the connection the disk sits on, or ("", 0)."""
    dev = "/sys/block/%s/device" % name
    if kind == "nvme":
        # With NVMe multipath the namespace hangs off the subsystem; the
        # controller (nvme0 for nvme0n1) still has the PCIe device.
        pci = dev + "/device"
        if not read(pci + "/current_link_speed"):
            pci = "/sys/class/nvme/%s/device" % re.sub(r"n\d+$", "", name)
        gts = first_num(read(pci + "/current_link_speed"))
        lanes = int(first_num(read(pci + "/current_link_width")))
        gen = PCIE.get(gts)
        if gen and lanes:
            return "PCIe %s \u00d7%d" % (gen[0], lanes), round(gen[1] * lanes)
        return "", 0
    real = os.path.realpath(path("/sys/block", name))
    if kind == "usb":
        d = os.path.realpath(path(dev))
        while len(d) > len(ROOT.rstrip("/")) + 1:
            if os.path.exists(os.path.join(d, "speed")) and os.path.exists(os.path.join(d, "version")):
                try:
                    mbps = first_num(open(os.path.join(d, "speed")).read())
                except OSError:
                    mbps = 0
                if not mbps:
                    return "", 0
                rate = mbps * 1e6 / 8 if mbps <= 480 else mbps * 1e6 / 10 if mbps <= 5000 \
                    else mbps * 1e6 * 128 / 132 / 8
                label = "%g Gbit/s" % (mbps / 1000) if mbps >= 1000 else "%g Mbit/s" % mbps
                return "USB " + label, round(rate)
            d = os.path.dirname(d)
        return "", 0
    m = re.search(r"/ata(\d+)/", real)
    if m:
        gbps = first_num(read("/sys/class/ata_link/link%s/sata_spd" % m.group(1)))
        if gbps:
            return "SATA %g Gbit/s" % gbps, round(gbps * 1e9 / 10)
    return "", 0


def disks():
    try:
        data = json.loads(run(["lsblk", "-J", "-b", "-d", "-o", "NAME,MODEL,SIZE,ROTA,TRAN,TYPE,RM"]) or "{}")
    except ValueError:
        data = {}
    src = run(["findmnt", "-nro", "SOURCE", "/"]).strip().split("[")[0]
    # -s walks up from / through LUKS or LVM to the whole disk.
    system = ""
    for line in (run(["lsblk", "-nrso", "NAME,TYPE", src]).splitlines() if src else []):
        parts = line.split()
        if len(parts) == 2 and parts[1] == "disk":
            system = parts[0]
    out = []
    for d in data.get("blockdevices", []):
        if d.get("type") != "disk" or str(d.get("name", "")).startswith(("zram", "loop")):
            continue
        tran = str(d.get("tran") or "")
        rota = d.get("rota") in (True, "1", 1)
        name = str(d.get("name", ""))
        kind = "usb" if tran == "usb" else "nvme" if tran == "nvme" or name.startswith("nvme") \
            else "virtual" if name.startswith("vd") else "hdd" if rota else "ssd"
        # Card readers without a card, tiny virtual disks: not storage.
        if int(d.get("size") or 0) < 1e9:
            continue
        bus, top = link(name, kind)
        out.append({
            "bus": bus,
            "maxBytes": top,
            "name": d.get("name", ""),
            "model": re.sub(r"\s+", " ", str(d.get("model") or "")).strip(),
            "sizeBytes": int(d.get("size") or 0),
            "kind": kind,
            "system": d.get("name") == system,
        })
    out.sort(key=lambda d: (not d["system"], d["kind"] == "usb", d["name"]))
    return out


def displays():
    try:
        mons = json.loads(run(["hyprctl", "monitors", "-j"]) or "[]")
    except ValueError:
        mons = []
    return [{
        "name": m.get("name", ""),
        "model": " ".join(x for x in (m.get("make", ""), m.get("model", "")) if x).strip(),
        "width": m.get("width", 0),
        "height": m.get("height", 0),
        "refresh": round(float(m.get("refreshRate") or 0)),
        "scale": m.get("scale", 1),
    } for m in mons if not m.get("disabled")]


def main(argv):
    global ROOT
    if len(argv) == 2 and argv[0] == "--root":
        ROOT = argv[1]
    print(json.dumps({
        "cpu": cpu(), "gpus": gpus(), "memory": memory(), "board": board(),
        "disks": disks(), "displays": displays(),
    }, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
