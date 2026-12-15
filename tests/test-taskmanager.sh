#!/usr/bin/env bash
# The Taskmanager: what it measures, how it splits the machine into apps,
# and that ending an app is always confirmed, never hits the desktop or
# system services, and never kills the shell for one of its windows.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QS="$ROOT/stow/shell/.config/quickshell/modern"
FAIL=0
err() { printf 'test-taskmanager: FAIL %s\n' "$*" >&2; FAIL=1; }
ok() { printf 'test-taskmanager: ok %s\n' "$*"; }

# --- the model (Services/taskmgrModel.js) under node -------------------
if command -v node >/dev/null 2>&1; then
    if node - "$QS/Services/taskmgrModel.js" <<'JS'; then ok "model: ownership, sorting, figures, Leistung cards"; else FAIL=1; fi
const fs = require("fs");
const src = fs.readFileSync(process.argv[2], "utf8").replace(/^\.pragma library\s*/m, "");
const M = new Function(src + "; return { rows, members, sorted, keepOrder, push, percent, bytes, rate, rateScale, categories, HISTORY };")();
let fail = 0;
const bad = (m) => { console.error("test-taskmanager: FAIL " + m); fail = 1; };
const eq = (a, b, m) => JSON.stringify(a) === JSON.stringify(b) || bad(m + ": " + JSON.stringify(a) + " != " + JSON.stringify(b));

// pid, ppid, cpu, rss, io, name
const procs = [
    [100, 1, 0.5, 100, 0, "Hyprland"],
    [200, 100, 10, 500, 7, "vivaldi-bin"], [201, 200, 5, 300, 3, "vivaldi-bin"], [202, 201, 1, 50, 0, "vivaldi-bin"],
    [300, 100, 1, 50, 0, "kitty"], [301, 300, 0, 1, 0, "bash"], [302, 301, 20, 200, 0, "steam"], [303, 302, 4, 40, 0, "steamwebhelper"],
    [304, 301, 2, 9, 0, "htop"],
    [400, 1, 2, 400, 0, "qs"], [401, 400, 0.5, 10, 0, "python3"],
    [500, 1, 0.1, 20, 0, "pipewire"],
    [600, 1, 0.3, 60, 0, "qs"], [601, 600, 0.2, 5, 0, "python3"],
];
const entries = [
    { kind: "window", cls: "kitty", title: "kitty", pid: 300, pids: [300], address: "a1" },
    { kind: "window", cls: "vivaldi-stable", title: "Vivaldi", pid: 200, pids: [200], address: "a2", background: false },
    { kind: "window", cls: "steam", title: "Steam", pid: 302, pids: [302], address: "a3" },
    { kind: "window", cls: "org.quickshell", title: "Einstellungen", pid: 400, pids: [400], address: "a4" },
    { kind: "window", cls: "modern.taskmanager", title: "Taskmanager", pid: 600, pids: [600], address: "a5" },
    { kind: "process", cls: "gone", title: "Gone", pids: [999], desktopId: "gone.desktop" },
    { kind: "window", cls: "zombie", title: "Zombie", pids: [998], address: "a6" },
];
const r = M.rows(entries, procs, "modern.taskmanager");
const by = Object.fromEntries(r.apps.map(a => [a.title, a]));
eq(r.apps.map(a => a.title), ["kitty", "Vivaldi", "Steam", "Einstellungen", "Zombie"], "rows: own window and dead process rows left out");
eq([by.Vivaldi.cpu, by.Vivaldi.mem, by.Vivaldi.io, by.Vivaldi.count], [16, 850, 10, 3], "an app counts every process below it");
eq([by.Steam.cpu, by.Steam.count], [24, 2], "a program started from a terminal stays its own app");
eq([by.kitty.cpu, by.kitty.count], [3, 3], "the terminal keeps its shell and other children");
// Steam's window is steamwebhelper: the "steam" launcher above it and the
// launcher's other children (shader caching) count for Steam too.
const steamProcs = [[1, 0, 0, 0, 0, "systemd"], [700, 1, 0, 0, 0, "steam.sh"], [701, 700, 2, 10, 0, "steam"],
    [702, 701, 1, 20, 0, "steamwebhelper"], [703, 701, 25, 500, 9, "fossilize_replay"], [704, 1, 1, 5, 0, "pipewire"]];
const sr = M.rows([{ kind: "window", cls: "steam", title: "Steam", pid: 702, pids: [702], address: "s1" }], steamProcs, "");
eq([sr.apps[0].count, sr.apps[0].cpu], [4, 28], "an app takes its same-named launcher and that launcher's other children");
eq(sr.system[1].count, 1, "unrelated services stay background services");
eq([by.Einstellungen.shared, by.Einstellungen.cpu, by.Einstellungen.closable], [true, 0, true], "a shell window shows no figures of its own");
eq([by.Zombie.count, by.Zombie.closable], [0, true], "a window whose processes are gone can still be closed");
const [desk, svc] = r.system;
eq([desk.id, desk.count, desk.cpu, desk.closable], ["system:desktop", 4, 3, false], "the desktop row holds the shell and this window");
eq([svc.id, svc.count, svc.closable], ["system:services", 2, false], "everything else is background services");
const total = r.apps.reduce((n, a) => n + a.count, 0) + r.system.reduce((n, a) => n + a.count, 0);
eq(total, procs.length, "every process is counted exactly once");
eq(M.rows([entries[0], entries[0]], procs, "").apps.map(a => a.count), [5, 0], "the same pids in two rows count once");
eq(M.rows(null, null, "").apps, [], "no data is no rows");
// A root build started from a terminal (sudo) counts for the terminal;
// root daemons nobody started go to the system processes row.
const rootProcs = procs.concat([[700, 301, 0, 1, 0, "sudo", 0, 0], [701, 700, 90, 500, 0, "mkarchiso", 0, 0],
    [800, 1, 3, 70, 0, "cupsd", 0, 0]]);
const rr = M.rows([entries[0]], rootProcs, "");
eq([rr.apps[0].title, rr.apps[0].cpu, rr.apps[0].count], ["kitty", 117, 7], "a sudo build counts for the terminal that started it");
eq([rr.system[2].id, rr.system[2].count, rr.system[2].cpu, rr.system[2].closable], ["system:root", 1, 3, false], "other users' daemons are system processes");
eq(rr.system.reduce((n, a) => n + a.count, 0) + rr.apps[0].count, rootProcs.length, "every process counted once, root ones too");
// A web app is a window of the browser's own processes; the first row
// to name them owns the figures, the other says where it runs.
const web = M.rows([
    { kind: "window", cls: "vivaldi-stable", title: "Postfach", pid: 200, pids: [200] },
    { kind: "window", cls: "vivaldi-web.whatsapp.com__-Default", title: "WhatsApp Web", pid: 200, pids: [200] },
], procs, "", e => e.cls === "vivaldi-stable" ? "Vivaldi" : "").apps;
eq(web.map(a => [a.title, a.detail, a.count, a.sharedWith]),
   [["Vivaldi", "Postfach", 3, ""], ["WhatsApp Web", "", 0, "Vivaldi"]], "a web app says which browser it runs in");
const first = M.rows([
    { kind: "window", cls: "vivaldi-mail.proton.me__-Default", title: "Postfach", pid: 200, pids: [200] },
    { kind: "window", cls: "vivaldi-stable", title: "Watch", pid: 200, pids: [200] },
], procs, "", e => e.cls === "vivaldi-stable" ? "Vivaldi" : "Proton Mail").apps;
eq(first.map(a => [a.title, a.count, a.sharedWith]), [["Proton Mail", 0, "Vivaldi"], ["Vivaldi", 3, ""]],
   "the browser owns its processes even when a web app is listed first");
const A = [{ id: "a", cpu: 5 }, { id: "b", cpu: 9 }, { id: "c", cpu: 1 }];
eq(M.keepOrder(A, ["c", "a", "gone"], false).map(r => r.id), ["c", "a", "b"], "rows keep their place, new ones join at the end");
eq(M.keepOrder(A, ["c", "a"], true).map(r => r.id), ["a", "b", "c"], "a resort takes the new order");
eq(M.keepOrder(A, [], false).map(r => r.id), ["a", "b", "c"], "the first fill is sorted");
eq(M.rows([Object.assign({}, entries[1], { title: "Watch — Vivaldi" })], procs, "", () => "Vivaldi").apps.map(a => [a.title, a.detail]),
   [["Vivaldi", "Watch — Vivaldi"]], "the app's name leads, the window title is the detail line");
eq(M.rows([entries[1]], procs, "", () => "Vivaldi").apps[0].detail, "", "no detail when the title is the name");

eq(M.sorted(r.apps, "cpu", true).map(a => a.title), ["Steam", "Vivaldi", "kitty", "Einstellungen", "Zombie"], "sort by CPU, highest first, ties keep order");
eq(M.sorted(r.apps, "name", false).map(a => a.title), ["Einstellungen", "kitty", "Steam", "Vivaldi", "Zombie"], "sort by name A–Z");
eq(M.sorted(r.apps, "mem", false)[0].title, "Einstellungen", "sort by memory, lowest first");
eq(M.sorted(r.apps, "nonsense", true)[0].title, "Steam", "an unknown column sorts by CPU");
const g = M.rows([entries[1], entries[2]], procs.map(p => p[0] === 201 ? p.concat([30]) : p[0] === 303 ? p.concat([80]) : p[0] === 302 ? p.concat([40]) : p), "").apps;
eq(g.map(a => [a.title, a.gpu]), [["Vivaldi", 30], ["Steam", 100]], "GPU per app adds its processes, at most 100 %");
eq(M.sorted(g, "gpu", true)[0].title, "Steam", "sort by GPU");

// The rows add up to the machine's figures: the rest is "kernel and other",
// an overshoot (graphics and compute overlapping) is scaled down evenly.
const tot = (r2) => ["cpu", "gpu", "mem"].map(k => Math.round(r2.apps.concat(r2.system).reduce((a, x) => a + x[k], 0) * 10) / 10);
let rc = M.rows([entries[1], entries[2]], procs, "", null, { cpu: 90, gpu: 50, mem: 10 * 1073741824 });
eq(tot(rc), [90, 50, 10 * 1073741824], "apps and system rows add up to the total line");
eq(rc.system[rc.system.length - 1].id, "system:kernel", "the rest is its own row");
const over = procs.map(p => p[0] === 201 ? p.concat([60]) : p[0] === 303 ? p.concat([70]) : p);
rc = M.rows([entries[1], entries[2]], over, "", null, { cpu: 90, gpu: 65, mem: 10 * 1073741824 });
eq(tot(rc)[1], 65, "too much GPU per app is scaled down to the machine's figure");
eq(rc.apps.map(a => a.gpu), [30, 35], "evenly");
eq(M.rows([entries[1]], procs, "", null, {}).system.map(x => x.id).indexOf("system:kernel"), -1, "no totals, no extra row");

// A row's accordion: one line per program, with how many processes, busiest first.
const mem = M.members([1, 2, 3, 4], { byPid: { 1: { pid: 1, name: "Hyprland", cpu: 2, gpu: 30, mem: 100, io: 0 },
    2: { pid: 2, name: "Hyprland", cpu: 1, gpu: 10, mem: 50, io: 5 }, 3: { pid: 3, name: "pipewire", cpu: 3, gpu: 0, mem: 20, io: 0 },
    4: { pid: 4, name: "idle", cpu: 0, gpu: 0, mem: 900, io: 0 } } });
eq(mem.map(m => [m.name, m.count, m.cpu, m.gpu, m.mem, m.io]),
   [["Hyprland", 2, 3, 40, 150, 5], ["pipewire", 1, 3, 0, 20, 0], ["idle", 1, 0, 0, 900, 0]], "a row lists its programs, busiest first");
eq(M.rows([entries[1]], procs, "", null, {}).system[1].members.length > 0, true, "system rows carry their programs");

let h = [];
for (let i = 0; i < 70; i++) h = M.push(h, i);
eq([h.length, h[0], h[59]], [M.HISTORY, 10, 69], "history keeps the last minute");
eq(M.push([], -5), [0], "a negative sample is zero");
eq([M.percent(0), M.percent(0.43), M.percent(12.6), M.percent(undefined)], ["0 %", "0.4 %", "13 %", "0 %"], "percentages");
eq([M.bytes(512), M.bytes(5 * 1048576), M.bytes(500 * 1048576), M.bytes(3 * 1073741824)], ["1 KB", "5.0 MB", "500 MB", "3.0 GB"], "sizes");
eq(M.rate(2048), "2 KB/s", "rates");
eq([M.rateScale([0], [0]), M.rateScale([3e6], [])], [1048576, 4194304], "rate graphs scale to a round step, at least 1 MB/s");

const now = { cpu: 12.5, cpuMHz: 4350, cpuTemp: 61.4, load: 1.234, cores: 16, gpu: -1, gpuTemp: 0, vramTotal: 0,
    ramUsed: 8 * 1073741824, ramTotal: 32 * 1073741824, swapUsed: 0, swapTotal: 0, diskRead: 1048576, diskWrite: 0,
    netDown: 2048, netUp: 1024, diskUsed: 100 * 1073741824, diskTotal: 1000 * 1073741824, procs: procs };
const d = { cpu: "AMD Ryzen 7", gpu: "", details: { cpu: { cores: 8, threads: 16 }, memory: { type: "DDR5", configuredMTs: 6000, slots: 4, slotsUsed: 2 },
    disks: [{ name: "nvme0n1", model: "Samsung 990", system: true, bus: "PCIe 4.0 ×4" }] } };
let cats = M.categories(now, {}, d);
eq(cats.map(c => c.id), ["cpu", "ram", "disk", "net"], "no GPU card when the machine reports no GPU");
const stat = (c, k) => (c.stats.find(s => s.key === "taskManager.stat." + k) || {}).value;
eq([cats[0].value, stat(cats[0], "clock"), stat(cats[0], "temp"), stat(cats[0], "cores"), stat(cats[0], "processes")],
   ["13 %", "4.35 GHz", "61 °C", "8 / 16", "14"], "processor figures");
eq([cats[1].value, cats[1].name, stat(cats[1], "swap"), stat(cats[1], "slots")], ["8.0 / 32.0 GB", "DDR5 · 6000 MT/s", "–", "2 / 4"], "memory figures");
eq([cats[2].name, stat(cats[2], "read"), stat(cats[2], "link")], ["Samsung 990", "1.0 MB/s", "PCIe 4.0 ×4"], "storage figures");
cats = M.categories(Object.assign({}, now, { gpu: 40, gpuTemp: 55, vramUsed: 1073741824, vramTotal: 16 * 1073741824, gpuPower: 90 }), {}, d);
eq(cats.map(c => c.id), ["cpu", "gpu", "ram", "disk", "net"], "cards: processor, graphics, memory, storage, network");
const gpu = cats.find(c => c.id === "gpu");
eq([gpu.value, stat(gpu, "vram"), stat(gpu, "power")], ["40 %", "1.0 / 16.0 GB", "90 W"], "graphics figures");
eq(M.categories({}, {}, null).map(c => c.value), ["0 %", "–", "0 KB/s", "0 KB/s"], "before the first sample: placeholders, no errors");
process.exit(fail);
JS
else
    printf 'test-taskmanager: skipped model (no node)\n'
fi

# --- the sampler (scripts/lib/taskmgr.py) on a made-up /proc ------------
if python3 - "$ROOT/scripts/lib" <<'PY'; then ok "sampler: names, owners, CPU and disk per process"; else FAIL=1; fi
import importlib, json, os, sys, tempfile
lib = sys.argv[1]
fails = []
def check(name, cond, got=None):
    if not cond:
        fails.append(name + ("" if got is None else ": %r" % (got,)))
def put(base, rel, text):
    p = os.path.join(base, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w").write(text)
def stat(pid, name, ppid, ticks, rss):
    rest = ["S", str(ppid)] + ["0"] * 9 + [str(ticks), "0"] + ["0"] * 8 + [str(rss)] + ["0"] * 20
    return "%d (%s) %s\n" % (pid, name, " ".join(rest))
uid = os.getuid()
with tempfile.TemporaryDirectory() as t:
    proc, sysd = os.path.join(t, "proc"), os.path.join(t, "sys")
    put(proc, "stat", "cpu  100 0 100 800 0 0 0 0\ncpu0 1 0 0 0\ncpu1 1 0 0 0\n")
    put(proc, "meminfo", "MemTotal: 1000 kB\nMemAvailable: 500 kB\n")
    for pid, name, ppid, ticks, owner in [(10, "Web Content", 1, 100, uid), (11, "odd) name (x", 10, 50, uid),
                                          (12, "rootd", 1, 999, uid + 1)]:
        put(proc, "%d/status" % pid, "Name:\t%s\nUid:\t%d\t%d\t%d\t%d\n%s" % (
            name, owner, owner, owner, owner, "RssAnon:\t    2048 kB\n" if pid == 10 else ""))
        put(proc, "%d/stat" % pid, stat(pid, name, ppid, ticks, 3))
    put(proc, "10/io", "rchar: 5\nread_bytes: 1000\nwrite_bytes: 1000\n")
    put(sysd, "class/drm/card1/device/gpu_busy_percent", "37\n")
    # A kernel thread is no program.
    put(proc, "2/status", "Name:\tkthreadd\nUid:\t0\t0\t0\t0\n")
    put(proc, "2/stat", stat(2, "kthreadd", 0, 5, 0))
    put(proc, "30/status", "Name:\tkworker\nUid:\t0\t0\t0\t0\n")
    put(proc, "30/stat", stat(30, "kworker/0:1", 2, 5, 0))
    # GPU clients: pid 10 holds one on two fds, pid 11 shares the same
    # client (inherited) and an fd that is no GPU.
    def drm(pid, fd, cid, gfx, comp):
        put(proc, "%d/fdinfo/%d" % (pid, fd), "pos: 0\ndrm-driver: amdgpu\ndrm-pdev: 0000:03:00.0\n"
            "drm-client-id: %d\ndrm-engine-gfx: %d ns\ndrm-engine-compute: %d ns\n" % (cid, gfx, comp))
        os.makedirs(os.path.join(proc, "%d/fd" % pid), exist_ok=True)
        link = os.path.join(proc, "%d/fd/%d" % (pid, fd))
        if not os.path.lexists(link):
            os.symlink("/dev/dri/renderD128", link)
    drm(10, 5, 7, 1000, 0); drm(10, 6, 7, 1000, 0); drm(11, 3, 7, 1000, 0)
    os.symlink("/tmp/not-a-gpu", os.path.join(proc, "11/fd/4"))
    os.environ["MODERN_HW_PROC"], os.environ["MODERN_HW_SYS"] = proc, sysd
    sys.path.insert(0, lib)
    import hw_live, taskmgr
    importlib.reload(hw_live); importlib.reload(taskmgr)
    st = taskmgr.parse_stat(stat(11, "odd) name (x", 10, 50, 3))
    check("a name with brackets and spaces", st and st[0] == "odd) name (x" and st[1] == 10, st)
    check("broken stat lines are skipped", taskmgr.parse_stat("garbage") is None and taskmgr.parse_stat("1 (x) S") is None)
    # The kernel keeps 15 characters of a name: completed from the command line.
    put(proc, "40/cmdline", "/home/u/.steam/ubuntu12_64/fossilize_replay\0--master-process\0")
    put(proc, "41/cmdline", "/usr/bin/other-tool\0")
    check("a cut name is completed from the command line",
          taskmgr.full_name(os.path.join(proc, "40"), 40, "fossilize_repla") == "fossilize_replay"
          and taskmgr.full_name(os.path.join(proc, "41"), 41, "something_else_") == "something_else_"
          and taskmgr.full_name(os.path.join(proc, "41"), 41, "short") == "short")
    s = taskmgr.Sampler(uid)
    first = s.sample()
    mine = {p[0]: p[7] for p in first["procs"]}
    check("other users' processes are listed and marked", mine == {10: 1, 11: 1, 12: 0}, mine)
    check("first sample has no rates", all(p[2] == 0 and p[4] == 0 for p in first["procs"]), first["procs"])
    check("GPU use from the driver", first["gpu"] == 37, first["gpu"])
    check("logical CPUs", first["cores"] == 2, first["cores"])
    put(proc, "stat", "cpu  200 0 200 900 0 0 0 0\ncpu0 1 0 0 0\ncpu1 1 0 0 0\n")
    put(proc, "10/stat", stat(10, "Web Content", 1, 100 + taskmgr.HZ, 3))
    put(proc, "10/io", "read_bytes: 3000\nwrite_bytes: 1000\n")
    drm(10, 5, 7, 1000 + 250_000_000, 600_000_000); drm(10, 6, 7, 1000 + 250_000_000, 600_000_000)
    drm(11, 3, 7, 1000 + 250_000_000, 600_000_000)
    # pid 11 died and came back with another parent: no jump.
    put(proc, "11/stat", stat(11, "new", 1, 5000, 3))
    s.last -= 1.0
    second = s.sample()
    by = {p[0]: p for p in second["procs"]}
    check("machine CPU from /proc/stat", abs(second["cpu"] - 66.7) < 0.2, second["cpu"])
    check("process CPU as a share of all cores", 45 <= by[10][2] <= 55, by[10])
    check("process disk rate", 1500 <= by[10][4] <= 2100, by[10])
    check("a reused pid starts over", by[11][2] == 0, by[11])
    check("memory is private memory (RssAnon), not shared pages", by[10][3] == 2048 * 1024, by[10])
    check("without RssAnon, RSS", by[11][3] == 3 * taskmgr.PAGE, by[11])
    check("GPU: graphics and compute added up, a shared client counted once", 82 <= by[10][6] <= 88 and by[11][6] == 0, (by[10], by[11]))
    check("GPU: a video engine counts on its own", taskmgr.client_busy({"gfx": 10, "dec": 900}, {"gfx": 0, "dec": 0}) == 900)
    s.busy_seen = [20, 40, None]
    put(sysd, "class/drm/card1/device/gpu_busy_percent", "90\n")
    s.last -= 1.0
    check("the machine GPU figure is averaged between samples", s.sample()["gpu"] == 50)
    check("GPU per process is reported", second["gpuProcs"] is True)
    check("only GPU fds are read", taskmgr.drm_fds(11) == ["3"], taskmgr.drm_fds(11))
    for k in ("cpu", "cores", "gpu", "diskUsed", "diskTotal", "ramUsed", "netDown", "procs"):
        check("sample has " + k, k in second)
    json.dumps(second)
for f in fails:
    print("test-taskmanager: FAIL " + f, file=sys.stderr)
sys.exit(1 if fails else 0)
PY

out=$(timeout 20 python3 "$ROOT/scripts/lib/taskmgr.py" --once 2>&1 || true)
if printf '%s' "$out" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["procs"] and d["ramTotal"] > 0' 2>/dev/null; then
    ok "sampler runs on this machine"
else
    err "taskmgr.py --once: ${out:0:300}"
fi

# --- safety -------------------------------------------------------------
if grep -Eq 'os\.kill|signal\.|killpg|SIGKILL|SIGTERM|"kill"' "$ROOT/scripts/lib/taskmgr.py" "$ROOT/scripts/lib/hw_live.py"; then
    err "the sampler must only read, never signal a process"
else
    ok "the sampler only reads"
fi
TM="$QS/Services/TaskManager.qml"
if grep -Fq 'row.closable !== true || !row.entry' "$TM" && [ "$(grep -c 'Taskbar.close(' "$TM")" = 1 ] \
    && ! grep -Eq 'execDetached\(\[.*kill|Hypr\.(kill|forceKill)' "$TM" "$QS/Modules/TaskManager/"*.qml; then
    ok "ending an app goes only through Taskbar.close after the confirm"
else
    err "TaskManager must end apps only via confirm() → Taskbar.close"
fi
if grep -Fq 'onConfirmed: TaskManager.confirm()' "$QS/Modules/TaskManager/TaskManagerWindow.qml" \
    && grep -Fq 'onEndRequested: (id) => TaskManager.ask(' "$QS/Modules/TaskManager/AppsPage.qml"; then
    ok "End asks first"
else
    err "End must open the confirm dialog"
fi
if awk '/function close\(entry/,/^    }$/' "$QS/Services/Taskbar.qml" | grep -Fq 'indexOf("quickshell") !== -1' \
    && awk '/indexOf\("quickshell"\) !== -1/,/return;/' "$QS/Services/Taskbar.qml" | grep -Fq 'Hypr.closeWindow' \
    && ! awk '/indexOf\("quickshell"\) !== -1/,/return;/' "$QS/Services/Taskbar.qml" | grep -Eq 'killWindow|killEntry'; then
    ok "a shell window closes; the shell is never killed for it"
else
    err "Taskbar.close must close shell windows instead of killing their client"
fi
if grep -Eq '"qs", "quickshell"|"qs",' "$ROOT/scripts/kill-app.sh" && grep -Fq '"hyprland"' "$ROOT/scripts/kill-app.sh"; then
    ok "kill-app.sh still guards the shell and Hyprland"
else
    err "kill-app.sh lost its protected names"
fi

# --- accessibility --------------------------------------------------------
TMM="$QS/Modules/TaskManager"
a11y_ok=1
grep -Fq 'Accessible.role: Accessible.ListItem' "$TMM/AppRow.qml" || a11y_ok=0
grep -Fq 'taskManager.a11y.row' "$TMM/AppRow.qml" || a11y_ok=0
grep -Fq 'event.key === Qt.Key_Delete) && root.closable' "$TMM/AppRow.qml" || a11y_ok=0
grep -Fq 'activeFocusOnTab: true' "$TMM/AppRow.qml" || a11y_ok=0
grep -Fq 'Accessible.role: Accessible.Chart' "$QS/Widgets/MLineChart.qml" || a11y_ok=0
grep -Fq 'taskManager.a11y.chart' "$TMM/PerfDetail.qml" || a11y_ok=0
grep -Fq 'Accessible.role: Accessible.StaticText' "$TMM/PerfDetail.qml" || a11y_ok=0
grep -Fq 'Accessible.onPressAction: TaskManager.sortBy' "$TMM/AppsHeader.qml" || a11y_ok=0
grep -Fq 'onMoveRequested' "$TMM/PerfPage.qml" || a11y_ok=0
grep -Fq 'onMoveRequested' "$TMM/AppsPage.qml" || a11y_ok=0
grep -Fq 'Keys.onRightPressed: root.contentRequested()' "$TMM/Nav.qml" || a11y_ok=0
grep -Fq 'Keys.onDownPressed: root._go("apps")' "$TMM/Nav.qml" || a11y_ok=0
grep -Fq 'Keys.onLeftPressed: root.navRequested()' "$TMM/PerfPage.qml" || a11y_ok=0
grep -Fq 'Keys.onLeftPressed: root.navRequested()' "$TMM/AppsPage.qml" || a11y_ok=0
grep -Fq 'Component.onCompleted: Qt.callLater(() => nav.focusCurrent())' "$TMM/TaskManagerWindow.qml" || a11y_ok=0
if [ "$a11y_ok" = 1 ]; then
    ok "rows, cards, charts and column headers have names and keys for screen readers and the keyboard"
else
    err "Taskmanager lost a screen-reader name or keyboard path"
fi

# --- how it opens -------------------------------------------------------
KB="$ROOT/stow/hypr/.config/hypr/modules/keybinds.lua"
if grep -Fq 'taskbar = task_manager,' "$KB" && grep -Fq 'dispatch_exec("bash " .. paths.scripts .. "/modern-taskmanager --toggle")' "$KB" \
    && awk '/^local function task_manager/,/^end/' "$KB" | grep -Fq 'games.toggle_fullscreen()' \
    && grep -Fq '"taskbar": "SUPER + DELETE"' "$ROOT/stow/modern/.config/modern/config.default.json"; then
    ok "SUPER + DELETE opens the Taskmanager, above a fullscreen game too"
else
    err "SUPER + DELETE must run modern-taskmanager"
fi
if grep -Fq 'TaskManager.launch("performance")' "$QS/Modules/Notifications/Stats.qml" && grep -Fq 'Notifications.hide()' "$QS/Modules/Notifications/Stats.qml"; then
    ok "the control panel opens it beside Leistung"
else
    err "control panel needs the Taskmanager button"
fi
if grep -Rq 'LiveView\|SystemLive' "$QS/Modules/Settings" "$QS/Services/qmldir"; then
    err "Settings → Overview must not keep the live section"
else
    ok "Settings → Overview has no live section any more"
fi
tw=$(sed -n 's/.*taskManagerWidth: root.spacing.xxl \* \([0-9]*\) + root.spacing.lg.*/\1/p' "$QS/Commons/Tokens.qml")
th=$(sed -n 's/.*taskManagerHeight: root.spacing.xxl \* \([0-9]*\) + root.spacing.lg.*/\1/p' "$QS/Commons/Tokens.qml")
if [ -n "$tw" ] && grep -Fq "class = \"modern.taskmanager\", size = { $((tw * 32 + 16)), $((th * 32 + 16)) }" "$ROOT/stow/hypr/.config/hypr/modules/windows.lua"; then
    ok "the window rule matches the window size"
else
    err "windows.lua modern-taskmanager size must equal Tokens.window.taskManager*"
fi
if head -1 "$QS/taskmanager.qml" | grep -Fq '//@ pragma AppId modern.taskmanager'; then
    ok "its own process with its own window class"
else
    err "taskmanager.qml must set AppId modern.taskmanager"
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"
cat >"$work/bin/hyprctl" <<'X'
#!/bin/sh
[ "$1 $2" = "clients -j" ] && printf '%s\n' "${CLIENTS:-[]}"
[ "$1 $2" = "activewindow -j" ] && printf '%s\n' "${ACTIVE:-{\}}"
exit 0
X
chmod +x "$work/bin/hyprctl"
open=$(PATH="$work/bin:$PATH" CLIENTS='[{"class":"kitty","address":"0x1"},{"class":"modern.taskmanager","address":"0xabc"}]' \
    MODERN_TASKMANAGER_DRY=1 "$ROOT/scripts/modern-taskmanager")
fresh=$(PATH="$work/bin:$PATH" MODERN_TASKMANAGER_DRY=1 XDG_CONFIG_HOME="$work" "$ROOT/scripts/modern-taskmanager")
if [ "$open" = "focus 0xabc" ] && [ "$fresh" = "start $work/quickshell/modern/taskmanager.qml" ]; then
    ok "one window: a second start brings the open one forward"
else
    err "modern-taskmanager: open='$open' fresh='$fresh'"
fi
both='[{"class":"modern.taskmanager","address":"0xabc"}]'
shut=$(PATH="$work/bin:$PATH" CLIENTS="$both" ACTIVE='{"address":"0xabc"}' MODERN_TASKMANAGER_DRY=1 "$ROOT/scripts/modern-taskmanager" --toggle)
behind=$(PATH="$work/bin:$PATH" CLIENTS="$both" ACTIVE='{"address":"0x1"}' MODERN_TASKMANAGER_DRY=1 "$ROOT/scripts/modern-taskmanager" --toggle)
button=$(PATH="$work/bin:$PATH" CLIENTS="$both" ACTIVE='{"address":"0xabc"}' MODERN_TASKMANAGER_DRY=1 "$ROOT/scripts/modern-taskmanager")
paged=$(PATH="$work/bin:$PATH" CLIENTS="$both" ACTIVE='{"address":"0x1"}' MODERN_TASKMANAGER_DRY=1 "$ROOT/scripts/modern-taskmanager" --page apps)
newpage=$(PATH="$work/bin:$PATH" MODERN_TASKMANAGER_DRY=1 XDG_CONFIG_HOME="$work" "$ROOT/scripts/modern-taskmanager" --page apps)
oddpage=$(PATH="$work/bin:$PATH" MODERN_TASKMANAGER_DRY=1 XDG_CONFIG_HOME="$work" "$ROOT/scripts/modern-taskmanager" --page 'bogus;page')
if [ "$paged" = "focus 0xabc page apps" ] && [ "$newpage" = "start $work/quickshell/modern/taskmanager.qml page apps" ] \
    && [ "$oddpage" = "start $work/quickshell/modern/taskmanager.qml" ] \
    && grep 'actions: MIconButton' "$QS/Modules/Bar/widgets/taskbar/Panel.qml" | grep -Fq 'TaskManager.launch("apps")' \
    && grep -Fq 'target: "taskmanager"' "$QS/Modules/TaskManager/Module.qml"; then
    ok "the Applications panel opens it on Apps; an unknown page is ignored"
else
    err "page: paged='$paged' new='$newpage' odd='$oddpage'"
fi
if [ "$shut" = "close 0xabc" ] && [ "$behind" = "focus 0xabc" ] && [ "$button" = "focus 0xabc" ]; then
    ok "SUPER + DELETE again closes it when in front, brings it forward when behind"
else
    err "toggle: shut='$shut' behind='$behind' button='$button'"
fi

[ "$FAIL" -eq 0 ] && printf 'test-taskmanager: ok\n'
exit "$FAIL"
