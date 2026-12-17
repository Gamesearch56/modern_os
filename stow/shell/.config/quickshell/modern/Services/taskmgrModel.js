// Taskmanager data, pure (tests/test-taskmanager.sh runs it under node).
//
// rows(): one row per application from Taskbar.entries with what its
// processes use, each process counted once: an app owns the processes it
// started (its pids and everything below them). What no app owns ends up
// in two rows that cannot be ended: the ModernOS desktop (the shell and
// this window) and background services (PipeWire, portals, Hyprland, …).
// A shell window (Settings, Files) is part of the desktop process, so its
// row shows no figures of its own and closes like its × button.
//
// procs: [[pid, ppid, cpu, memBytes, ioBytesPerSecond, name, gpu, mine], …]
// from scripts/lib/taskmgr.py (gpu and mine may be missing: older
// samples, then every process counts as this user's). Another user's
// process (a sudo build in a terminal) counts for the app that started
// it; one no app started goes to the "system processes" row.
.pragma library

var SHELL_NAMES = { "qs": true, "quickshell": true, ".quickshell-wra": true, ".quickshell-wrapped": true };
var HISTORY = 60;

function isShellWindow(entry) {
    return !!entry && entry.kind === "window"
        && String(entry.cls || "").toLowerCase().indexOf("quickshell") !== -1;
}

function index(procs) {
    var byPid = {}, kids = {};
    for (var i = 0; i < (procs || []).length; i++) {
        var p = procs[i];
        if (!p || p.length < 6)
            continue;
        var pid = Number(p[0]);
        byPid[pid] = { pid: pid, ppid: Number(p[1]), cpu: Number(p[2]) || 0, mem: Number(p[3]) || 0,
                       io: Number(p[4]) || 0, name: String(p[5] || ""), gpu: Number(p[6]) || 0,
                       mine: p.length > 7 ? !!p[7] : true };
        (kids[Number(p[1])] = kids[Number(p[1])] || []).push(pid);
    }
    return { byPid: byPid, kids: kids };
}

// Everything below roots that no one owns yet; the roots themselves are
// owned by `owner` already (pass one). Another app's own process stops
// the walk, so a program started from a terminal stays its own row.
function claim(roots, ix, claimed, owner) {
    var out = [], stack = [];
    for (var i = 0; i < roots.length; i++) {
        if (claimed[roots[i]] === owner)
            stack.push(roots[i]);
    }
    var seen = {};
    while (stack.length) {
        var pid = stack.pop();
        if (seen[pid])
            continue;
        seen[pid] = true;
        out.push(pid);
        var k = ix.kids[pid] || [];
        for (var j = 0; j < k.length; j++) {
            if (claimed[k[j]] === undefined || claimed[k[j]] === owner) {
                claimed[k[j]] = owner;
                stack.push(k[j]);
            }
        }
    }
    return out;
}

// A launcher above an app's process belongs to it when it carries the
// same name: Steam's window is steamwebhelper, under "steam", which also
// runs fossilize_replay (shader caching) and the game reaper. Without
// this they all landed in "background services".
function family(name) {
    return String(name || "").toLowerCase().replace(/\.(sh|bin)$/, "").replace(/[-_](bin|wrapper|launcher)$/, "");
}

function sameFamily(child, parent) {
    var a = family(child), b = family(parent);
    return a.length >= 4 && b.length >= 4 && (a.indexOf(b) === 0 || b.indexOf(a) === 0);
}

function climb(roots, ix, claimed, owner) {
    var out = [];
    for (var i = 0; i < roots.length; i++) {
        var p = ix.byPid[roots[i]];
        var up = p ? ix.byPid[p.ppid] : null;
        while (up && up.pid > 1 && up.mine && claimed[up.pid] === undefined && sameFamily(p.name, up.name)) {
            claimed[up.pid] = owner;
            out.push(up.pid);
            p = up;
            up = ix.byPid[p.ppid];
        }
    }
    return out;
}

// Pass one: each app owns its own pids (the first app to name a pid).
function own(roots, ix, claimed, owner) {
    var out = [];
    for (var i = 0; i < roots.length; i++) {
        var pid = Number(roots[i]);
        if (pid > 1 && ix.byPid[pid] && claimed[pid] === undefined) {
            claimed[pid] = owner;
            out.push(pid);
        }
    }
    return out;
}

function sum(pids, ix) {
    var r = { cpu: 0, gpu: 0, mem: 0, io: 0, count: pids.length };
    for (var i = 0; i < pids.length; i++) {
        var p = ix.byPid[pids[i]];
        r.cpu += p.cpu;
        r.gpu += p.gpu;
        r.mem += p.mem;
        r.io += p.io;
    }
    r.cpu = Math.round(r.cpu * 10) / 10;
    r.gpu = Math.min(100, Math.round(r.gpu * 10) / 10);
    r.members = members(pids, ix);
    return r;
}

// The processes of a row, one entry per program (a program with many
// processes counts once, with how many), busiest first: what the row's
// accordion lists, so a busy row shows which program it is.
function members(pids, ix) {
    var by = {};
    for (var i = 0; i < pids.length; i++) {
        var p = ix.byPid[pids[i]];
        var key = p.name || ("pid " + p.pid);
        var b = by[key] = by[key] || { name: key, count: 0, cpu: 0, gpu: 0, mem: 0, io: 0 };
        b.count += 1;
        b.cpu += p.cpu;
        b.gpu += p.gpu;
        b.mem += p.mem;
        b.io += p.io;
    }
    var list = [];
    for (var n in by) {
        var m = by[n];
        m.cpu = Math.round(m.cpu * 10) / 10;
        m.gpu = Math.min(100, Math.round(m.gpu * 10) / 10);
        list.push(m);
    }
    list.sort(function (a, b) {
        return Math.max(b.gpu, b.cpu) - Math.max(a.gpu, a.cpu) || b.mem - a.mem || (a.name < b.name ? -1 : 1);
    });
    return list;
}

// nameOf(entry) gives the app's name ("Vivaldi", "kitty"); the window
// title then becomes the row's detail. Without it the title is the name.
// A Chromium web app window (vivaldi-mail.proton.me__-Default) shares
// its browser's processes. The browser's own row owns them when there is
// one, so the figures sit on "Vivaldi", not on whichever app came first.
function isWebApp(entry) {
    return String((entry && entry.cls) || "").indexOf("__") !== -1;
}

// Make the rows add up to the machine's figures (totals: cpu and gpu in %,
// mem in bytes, from the same sample). Per process the kernel reports a
// little less than the machine (its own threads, root processes it does not
// let us read, memory no process owns: caches in use, GPU buffers, shared
// memory) and, for the GPU, a little more where graphics and compute overlap.
// Too much: every row is scaled down by the same factor. Too little: the
// rest is the "kernel and other" row. The list then sums to the total line.
function reconcile(list, total, key, step) {
    if (!(total >= 0))
        return 0;
    var sum = 0, i;
    for (i = 0; i < list.length; i++)
        sum += Number(list[i][key]) || 0;
    if (sum > total && sum > 0) {
        var f = total / sum;
        for (i = 0; i < list.length; i++)
            list[i][key] = Math.round((Number(list[i][key]) || 0) * f / step) * step;
        return 0;
    }
    return Math.max(0, Math.round((total - sum) / step) * step);
}

function rows(entries, procs, selfClass, nameOf, totals) {
    var ix = index(procs), claimed = {}, apps = [], roots = [];
    var mine = String(selfClass || "").toLowerCase();
    var list = (entries || []).filter(function (e) {
        return !!e && !(mine.length && String(e.cls || "").toLowerCase() === mine);
    });
    var order = list.map(function (e, n) { return n; });
    order.sort(function (a, b) { return (isWebApp(list[a]) ? 1 : 0) - (isWebApp(list[b]) ? 1 : 0) || a - b; });
    for (var n = 0; n < list.length; n++)
        roots.push([]);
    for (n = 0; n < order.length; n++) {
        var k = order[n], ent = list[k];
        roots[k] = isShellWindow(ent) ? [] : own((ent.pids || []).concat(ent.pid ? [ent.pid] : []), ix, claimed, k);
    }
    // After every app has its own pids, so no app climbs into another's.
    for (n = 0; n < order.length; n++)
        roots[order[n]] = roots[order[n]].concat(climb(roots[order[n]], ix, claimed, order[n]));
    var i, e;
    for (i = 0; i < list.length; i++) {
        e = list[i];
        var name = String((nameOf && nameOf(e)) || "");
        var title = String(e.title || e.cls || "");
        var row = {
            id: String(e.kind) + ":" + String(e.desktopId || e.address || e.cls || e.title || i),
            title: name || title, detail: name && name !== title ? title : "",
            sharedWith: "", icon: String(e.icon || ""), iconUrl: String(e.iconUrl || ""),
            background: e.background === true, closable: true, shared: isShellWindow(e), entry: e,
            cpu: 0, gpu: 0, mem: 0, io: 0, count: 0
        };
        if (!row.shared) {
            var s = sum(claim(roots[i], ix, claimed, i), ix);
            row.cpu = s.cpu; row.gpu = s.gpu; row.mem = s.mem; row.io = s.io; row.count = s.count;
            row.members = s.members;
            // Its processes are gone: a window still lists so it can be
            // closed, a bare process row does not.
            if (!s.count && e.kind !== "window")
                continue;
            // A web app runs in its browser's processes, which the
            // browser's row owns (isWebApp): say so instead of zeros.
            var pids = (e.pids || []).concat(e.pid ? [e.pid] : []);
            for (var q = 0; !s.count && q < pids.length; q++) {
                var by = claimed[Number(pids[q])];
                if (typeof by === "number" && by !== i) {
                    row.sharedWith = String((nameOf && nameOf(list[by])) || list[by].title || "");
                    break;
                }
            }
        }
        apps.push(row);
    }
    var shellRoots = [];
    for (var pid in ix.byPid) {
        if (claimed[pid] === undefined && ix.byPid[pid].mine && SHELL_NAMES[ix.byPid[pid].name.toLowerCase()])
            shellRoots.push(Number(pid));
    }
    var desk = sum(claim(own(shellRoots, ix, claimed, "desktop"), ix, claimed, "desktop"), ix);
    var rest = [], root = [];
    for (pid in ix.byPid) {
        if (claimed[pid] === undefined)
            (ix.byPid[pid].mine ? rest : root).push(Number(pid));
    }
    var bg = sum(own(rest, ix, claimed, "services"), ix);
    var sys = sum(own(root, ix, claimed, "system"), ix);
    var system = [
        { id: "system:desktop", titleKey: "taskManager.apps.desktop", icon: "modern-settings",
          closable: false, shared: false, background: false, cpu: desk.cpu, gpu: desk.gpu, mem: desk.mem, io: desk.io, count: desk.count, members: desk.members },
        { id: "system:services", titleKey: "taskManager.apps.services", icon: "preferences-system",
          closable: false, shared: false, background: true, cpu: bg.cpu, gpu: bg.gpu, mem: bg.mem, io: bg.io, count: bg.count, members: bg.members },
        { id: "system:root", titleKey: "taskManager.apps.root", icon: "system-run",
          closable: false, shared: false, background: true, cpu: sys.cpu, gpu: sys.gpu, mem: sys.mem, io: sys.io, count: sys.count, members: sys.members }
    ];
    var t = totals || {};
    var counted = apps.filter(function (a) { return !a.shared; }).concat(system);
    var other = { id: "system:kernel", titleKey: "taskManager.apps.kernel", icon: "cpu",
                  closable: false, shared: false, background: true, io: 0, count: 0,
                  cpu: reconcile(counted, t.cpu, "cpu", 0.1), gpu: reconcile(counted, t.gpu, "gpu", 0.1),
                  mem: reconcile(counted, t.mem, "mem", 1) };
    if (other.cpu > 0 || other.gpu > 0 || other.mem > 0)
        system.push(other);
    return { apps: apps, system: system, totals: { cpu: Number(t.cpu), gpu: t.gpu === undefined ? -1 : Number(t.gpu), mem: Number(t.mem) } };
}

// The list's order only changes when `resort` is true (every few seconds,
// or the user picked a column): rows keep their place in between, new
// ones join at the end, ended ones drop out. Figures still update.
function keepOrder(list, previousIds, resort) {
    if (resort || !previousIds || !previousIds.length)
        return list.slice();
    var byId = {}, out = [], used = {};
    for (var i = 0; i < list.length; i++)
        byId[list[i].id] = list[i];
    for (i = 0; i < previousIds.length; i++) {
        var r = byId[previousIds[i]];
        if (r && !used[r.id]) {
            out.push(r);
            used[r.id] = true;
        }
    }
    for (i = 0; i < list.length; i++) {
        if (!used[list[i].id])
            out.push(list[i]);
    }
    return out;
}

// Highest first for figures, A–Z for names. A shell window (no figures)
// sorts as zero. Ties keep the taskbar's order.
function sorted(list, column, descending) {
    var col = ["name", "cpu", "gpu", "mem", "io"].indexOf(column) >= 0 ? column : "cpu";
    var out = (list || []).map(function (r, i) { return { r: r, i: i }; });
    out.sort(function (a, b) {
        var d;
        if (col === "name")
            d = a.r.title.localeCompare(b.r.title);
        else
            d = (Number(a.r[col]) || 0) - (Number(b.r[col]) || 0);
        if (descending)
            d = -d;
        return d !== 0 ? d : a.i - b.i;
    });
    return out.map(function (x) { return x.r; });
}

function push(hist, value, cap) {
    var out = (hist || []).slice(), n = cap || HISTORY;
    out.push(Math.max(0, Number(value) || 0));
    while (out.length > n)
        out.shift();
    return out;
}

function percent(v) {
    var n = Math.max(0, Number(v) || 0);
    return (n < 10 && n > 0 ? n.toFixed(1) : String(Math.round(n))) + " %";
}

function bytes(b) {
    var v = Math.max(0, Number(b) || 0);
    if (v >= 1073741824)
        return (v / 1073741824).toFixed(1) + " GB";
    if (v >= 1048576)
        return (v / 1048576).toFixed(v >= 104857600 ? 0 : 1) + " MB";
    return Math.round(v / 1024) + " KB";
}

function rate(b) {
    return bytes(b) + "/s";
}

// Scale for a rate graph: the next round step above the peak so the line
// does not hug the top, never below 1 MB/s so an idle disk stays flat.
function rateScale(a, b) {
    var peak = 0, all = (a || []).concat(b || []);
    for (var i = 0; i < all.length; i++)
        peak = Math.max(peak, Number(all[i]) || 0);
    var step = 1048576;
    while (step < peak * 1.1)
        step *= 2;
    return step;
}

function gb(b) {
    return ((Number(b) || 0) / 1073741824).toFixed(1);
}

// The Leistung page: one card per part with its graph and its figures.
// now: a taskmgr.py sample; h: the histories (TaskManagerStats);
// d: Diagnostics ({ cpu, gpu, details }). Labels are translation keys.
function categories(now, h, d) {
    var s = now || {}, hw = (d && d.details) || {}, c = hw.cpu || {}, m = hw.memory || {};
    var g = (hw.gpus || [])[0] || {}, disk = ((hw.disks || []).filter(function (x) { return x.system; }))[0] || null;
    var dash = "–";
    var temp = function (v) { return v > 0 ? Math.round(v) + " °C" : dash; };
    var out = [];
    out.push({
        id: "cpu", titleKey: "taskManager.perf.cpu", name: String((d && d.cpu) || c.model || ""),
        value: percent(s.cpu), hist: h.cpu || [], hist2: [], max: 100, legend: [],
        stats: [
            { key: "taskManager.stat.usage", value: percent(s.cpu) },
            { key: "taskManager.stat.clock", value: s.cpuMHz ? (s.cpuMHz / 1000).toFixed(2) + " GHz" : dash },
            { key: "taskManager.stat.temp", value: temp(s.cpuTemp) },
            { key: "taskManager.stat.load", value: s.load !== undefined ? Number(s.load).toFixed(2) : dash },
            { key: "taskManager.stat.cores", value: c.cores ? c.cores + " / " + (c.threads || c.cores) : String(s.cores || dash) },
            { key: "taskManager.stat.processes", value: String((s.procs || []).length) }
        ]
    });
    var ramPct = s.ramTotal > 0 ? 100 * s.ramUsed / s.ramTotal : 0;
    out.push({
        id: "ram", titleKey: "taskManager.perf.ram",
        name: [m.type, m.configuredMTs || m.speedMTs ? (m.configuredMTs || m.speedMTs) + " MT/s" : ""].filter(Boolean).join(" · "),
        value: s.ramTotal > 0 ? gb(s.ramUsed) + " / " + gb(s.ramTotal) + " GB" : dash,
        hist: h.ram || [], hist2: [], max: 100, legend: [],
        stats: [
            { key: "taskManager.stat.usage", value: percent(ramPct) },
            { key: "taskManager.stat.used", value: bytes(s.ramUsed) },
            { key: "taskManager.stat.free", value: bytes(Math.max(0, (s.ramTotal || 0) - (s.ramUsed || 0))) },
            { key: "taskManager.stat.total", value: bytes(s.ramTotal) },
            { key: "taskManager.stat.swap", value: s.swapTotal > 0 ? gb(s.swapUsed) + " / " + gb(s.swapTotal) + " GB" : dash },
            { key: "taskManager.stat.slots", value: m.slots ? m.slotsUsed + " / " + m.slots : dash }
        ]
    });
    if ((s.gpu !== undefined && s.gpu >= 0) || s.vramTotal > 0 || s.gpuTemp > 0) {
        out.push({
            id: "gpu", titleKey: "taskManager.perf.gpu", name: String((d && d.gpu) || ""),
            value: s.gpu >= 0 ? percent(s.gpu) : dash, hist: h.gpu || [], hist2: [], max: 100, legend: [],
            stats: [
                { key: "taskManager.stat.usage", value: s.gpu >= 0 ? percent(s.gpu) : dash },
                { key: "taskManager.stat.temp", value: temp(s.gpuTemp) },
                { key: "taskManager.stat.vram", value: s.vramTotal > 0 ? gb(s.vramUsed) + " / " + gb(s.vramTotal) + " GB" : dash },
                { key: "taskManager.stat.power", value: s.gpuPower > 0 ? s.gpuPower + " W" : dash },
                { key: "taskManager.stat.driver", value: String(g.driver || dash) }
            ]
        });
    }
    out.push({
        id: "disk", titleKey: "taskManager.perf.disk", name: disk ? String(disk.model || disk.name || "") : "",
        value: rate((s.diskRead || 0) + (s.diskWrite || 0)), hist: h.diskRead || [], hist2: h.diskWrite || [],
        max: rateScale(h.diskRead, h.diskWrite), legend: ["taskManager.stat.read", "taskManager.stat.write"],
        stats: [
            { key: "taskManager.stat.read", value: rate(s.diskRead) },
            { key: "taskManager.stat.write", value: rate(s.diskWrite) },
            { key: "taskManager.stat.used", value: s.diskTotal > 0 ? gb(s.diskUsed) + " / " + gb(s.diskTotal) + " GB" : dash },
            { key: "taskManager.stat.link", value: disk && disk.bus ? String(disk.bus) : dash }
        ]
    });
    out.push({
        id: "net", titleKey: "taskManager.perf.net", name: "",
        value: rate(s.netDown), hist: h.netDown || [], hist2: h.netUp || [],
        max: rateScale(h.netDown, h.netUp), legend: ["taskManager.stat.down", "taskManager.stat.up"],
        stats: [
            { key: "taskManager.stat.down", value: rate(s.netDown) },
            { key: "taskManager.stat.up", value: rate(s.netUp) }
        ]
    });
    var order = ["cpu", "gpu", "ram", "disk", "net"];
    return out.sort(function (a, b) { return order.indexOf(a.id) - order.indexOf(b.id); });
}
