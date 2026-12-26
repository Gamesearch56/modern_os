// Hyprland IPC singleton. The only place the shell talks to Hyprland —
// workspaces, clients, monitors, dispatch. Modules never call hyprctl.
pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    readonly property var monitors: Hyprland.monitors
    readonly property var workspaces: Hyprland.workspaces
    readonly property var toplevels: Hyprland.toplevels
    readonly property var toplevelList: {
        void root.toplevels;
        const t = Hyprland.toplevels;
        if (!t)
            return [];
        const vals = t.values;
        if (!vals || vals.length === undefined)
            return [];
        // Quickshell keeps a window whose closewindow event it missed, and
        // refreshToplevels() never drops it (Steam's dock dot stayed after
        // quitting). Only windows Hyprland still lists count.
        const live = root._live;
        return live ? vals.filter(w => live[root._addrKey(w && w.address)] === true) : vals;
    }
    // Addresses from the last `hyprctl clients -j`, kept current by the
    // open/close events in between; null until the first answer.
    property var _live: null

    function _addrKey(a: var): string {
        return String(a || "").toLowerCase().replace(/^0x/, "");
    }
    readonly property var focusedWorkspace: Hyprland.focusedWorkspace
    readonly property var focusedToplevel: Hyprland.focusedToplevel
    readonly property bool focusedFullscreen: {
        void root.focusedToplevel;
        const t = root.focusedToplevel;
        if (!t)
            return false;
        const fs = t.fullscreen;
        if (fs === true || fs === 2 || fs === 3)
            return true;
        const ipc = t.lastIpcObject;
        if (!ipc)
            return false;
        const v = ipc.fullscreen;
        if (v === true || v === 2 || v === 3 || v === "2" || v === "3")
            return true;
        const c = ipc.fullscreenClient;
        return c === 2 || c === 3 || c === "2" || c === "3";
    }

    readonly property bool _lua: Hyprland.usingLua === true

    HyprMonitors {
        id: dump
        host: root
    }

    property alias monitorDump: dump.monitorDump
    property alias monitorGen: dump.monitorGen

    function refreshMonitorDump() { dump.refreshMonitorDump(); }
    function parseMode(spec: string): var { return dump.parseMode(spec); }
    function hzFor(mon: var): int { return dump.hzFor(mon); }
    function resolutionsFor(mon: var): var { return dump.resolutionsFor(mon); }
    function ratesFor(mon: var, w: int, h: int): var { return dump.ratesFor(mon, w, h); }
    function bestMode(mon: var, w: int, h: int, preferHz: real): string {
        return dump.bestMode(mon, w, h, preferHz);
    }
    function monitorByDesc(desc: string): var { return dump.monitorByDesc(desc); }
    function firstConnectedDescription(): string { return dump.firstConnectedDescription(); }
    function orderedMonitors(): var { return dump.ordered(); }
    function logicalWidth(mon: var): int { return dump.logicalWidth(mon); }

    function dispatch(cmd: string) {
        try {
            Hyprland.dispatch(cmd);
        } catch (e) {
            Logger.error("Hypr", "dispatch '" + cmd + "' failed: " + e);
        }
    }

    // Hyprland 0.55+ Lua IPC ignores hyprlang strings like "workspace 3".
    // Fixed mode jumps to the assigned monitor; dynamic stays on this one.
    function _rangeForIndex(idx: int): var {
        if (idx < 0)
            return null;
        const from = idx * 5 + 1;
        return ({ from: from, to: from + 4 });
    }

    function _monitorSelectorForWorkspace(id: int): string {
        if (id < 1)
            return "";
        const mon = root._sortedMonitors()[Math.floor((id - 1) / 5)];
        if (!mon)
            return "";
        const desc = String(mon.description || "");
        return desc.length ? ("desc:" + desc) : String(mon.name || "");
    }

    function focusWorkspace(id: int) {
        const mode = Config.monitors?.workspaceMode || "dynamic";
        if (mode === "fixed") {
            const sel = root._monitorSelectorForWorkspace(id);
            if (sel.length > 0) {
                if (root._lua)
                    root.dispatch("hl.dsp.workspace.move({ workspace = \"" + id + "\", monitor = \"" + sel + "\" })");
                else
                    root.dispatch("moveworkspacetomonitor " + id + " " + sel);
            }
        }
        if (root._lua) {
            if (mode === "fixed")
                root.dispatch("hl.dsp.focus({ workspace = " + id + " })");
            else
                root.dispatch("hl.dsp.focus({ workspace = " + id + ", on_current_monitor = true })");
        } else if (mode === "fixed") {
            root.dispatch("workspace " + id);
        } else {
            root.dispatch("focusworkspaceoncurrentmonitor " + id);
        }
    }

    function _pinWorkspace(id: int) {
        const mode = Config.monitors?.workspaceMode || "dynamic";
        if (mode !== "fixed")
            return;
        const sel = root._monitorSelectorForWorkspace(id);
        if (!sel.length)
            return;
        if (root._lua)
            root.dispatch("hl.dsp.workspace.move({ workspace = \"" + id + "\", monitor = \"" + sel + "\" })");
        else
            root.dispatch("moveworkspacetomonitor " + id + " " + sel);
    }

    function moveToWorkspace(id: int) {
        wins.moveWindowToWorkspace("", id);
    }

    function moveWindowToWorkspace(address: string, id: int, follow: var) {
        wins.moveWindowToWorkspace(address, id, follow);
    }

    function _rangeForId(id: int): var {
        if (id < 1)
            return null;
        return root._rangeForIndex(Math.floor((id - 1) / 5));
    }

    function nextFreeWorkspaceId(): int {
        const used = ({});
        const raw = Hyprland.workspaces?.values ?? [];
        for (let i = 0; i < raw.length; i++) {
            const n = Number(raw[i]?.id);
            if (n > 0)
                used[n] = true;
        }
        for (let id = 1; id <= 99; id++) {
            if (!used[id])
                return id;
        }
        return 0;
    }

    function closeWorkspace(id: int) {
        const n = Number(id);
        if (n <= 0)
            return;
        const mons = Hyprland.monitors?.values ?? [];
        let active = false;
        for (let i = 0; i < mons.length; i++) {
            const aw = mons[i]?.activeWorkspace;
            if (aw && Number(aw.id ?? aw) === n)
                active = true;
        }
        const range = root._rangeForId(n);
        const fallback = range ? (n > range.from ? n - 1 : (n < range.to ? n + 1 : 0)) : 0;
        if (active && fallback > 0)
            root.focusWorkspace(fallback);
        const list = Hyprland.toplevels?.values ?? [];
        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            const ws = t?.workspace ? Number(t.workspace.id) : 0;
            if (ws !== n)
                continue;
            const addr = wins._addrHypr(t.address);
            if (!addr.length)
                continue;
            if (root._lua)
                root.dispatch("hl.dsp.window.close({ window = \"address:" + addr + "\" })");
            else
                root.dispatch("closewindow address:" + addr);
        }
    }

    HyprWindows {
        id: wins
        host: root
    }

    function focusWindow(address: string) { wins.focusWindow(address); }
    function activateWindow(address: string) { wins.activateWindow(address); }
    function isWorkspaceToplevel(toplevel: var): bool { return wins.isWorkspaceToplevel(toplevel); }
    function moveToCurrentWorkspace(address: string) { wins.moveToCurrentWorkspace(address); }
    function moveToBackground(address: string) { wins.moveToBackground(address); }
    function raiseDesktop(desktopId: string): bool { return wins.raiseDesktop(desktopId); }
    function raiseApp(desktopId: string, appName: string, onMiss: var): bool {
        return wins.raiseApp(desktopId, appName, onMiss);
    }
    function raiseDesktopOrLaunch(desktopId: string, entry: var): bool {
        return wins.raiseDesktopOrLaunch(desktopId, entry);
    }
    function toplevelByAddress(address: string): var { return wins.toplevelByAddress(address); }
    function closeWindow(address: string) { wins.closeWindow(address); }
    function dismissWindow(address: string) { wins.dismissWindow(address); }
    function autostartIdOf(toplevel: var): string { return wins.autostartIdOf(toplevel); }
    function closeFocused(): string { return wins.closeFocused(); }
    function killWindow(address: string) { wins.killWindow(address); }
    function forceKillAutostart(desktopId: string): int {
        return wins.forceKillAutostart(desktopId);
    }

    function suppressAutostartRespawn(desktopId: string) {
        const skip = String(desktopId || "").replace(/\.desktop$/i, "");
        // The id lands inside a Lua long string; anything outside the
        // desktop-file-id alphabet could close it and run as Lua.
        if (!/^[A-Za-z0-9._+@-]+$/.test(skip)) {
            if (skip.length)
                Logger.warn("Hypr", `refusing autostart id ${JSON.stringify(skip)}`);
            return;
        }
        Quickshell.execDetached([
            "hyprctl", "eval",
            "do local n=[=[" + skip + "]=]; local b=_G.__modern_as_busy; "
                + "if type(b)~=\"table\" then b={}; _G.__modern_as_busy=b end; b[n]=true; "
                + "if hl.timer then hl.timer(function() "
                + "if type(_G.__modern_as_busy)==\"table\" then _G.__modern_as_busy[n]=nil end "
                + "end, { timeout = 20000, type = \"oneshot\" }) end end"
        ]);
    }

    function isAutostartWindow(toplevel: var): bool { return wins.isAutostartWindow(toplevel); }
    function matchesDesktop(toplevel: var, desktopId: string): bool { return wins.autostart.matchesDesktop(toplevel, desktopId); }
    function matchesDesktopClass(toplevel: var, desktopId: string): bool { return wins.autostart.matchesDesktopClass(toplevel, desktopId); }
    function isAutostartDesktop(desktopId: string): bool { return wins.autostart.isAutostartDesktop(desktopId); }
    function windowOnScreen(toplevel: var, screen: var): bool { return wins.windowOnScreen(toplevel, screen); }
    function toggleFloating(address: string) { wins.toggleFloating(address); }
    function toggleFullscreen(address: string) { wins.toggleFullscreen(address); }
    function toggleSplit(address: string) { wins.toggleSplit(address); }

    function reload() {
        if (root._lua)
            root.dispatch("hl.reload()");
        else
            root.dispatch("reload");
    }

    function keyword(key: string, value: string) {
        const k = String(key || "");
        if (!k.length)
            return;
        const v = String(value);
        if (root._lua) {
            const parts = k.split(":");
            if (parts.length !== 2)
                return;
            let lit = v;
            if (v !== "true" && v !== "false" && !/^-?\d+(\.\d+)?$/.test(v))
                lit = JSON.stringify(v);
            Quickshell.execDetached([
                "hyprctl", "eval",
                "hl.config({ " + parts[0] + " = { " + parts[1] + " = " + lit + " } })"
            ]);
            return;
        }
        Quickshell.execDetached(["hyprctl", "keyword", k, v]);
    }

    // Gaps to the screen edges: the sides (gapsOut), top and bottom
    // (gapsVertical).
    // Overrides preview a slider before it is saved.
    function setGapsOut(win: var, overrides: var) {
        const w = Object.assign({}, win || {}, overrides || {});
        const n = v => Math.max(0, Math.round(Number(v)));
        const side = n(w.gapsOut ?? 10);
        const top = n(w.gapsVertical ?? side);
        const bottom = top;
        if (root._lua)
            Quickshell.execDetached(["hyprctl", "eval",
                "hl.config({ general = { gaps_out = { top = " + top + ", right = " + side
                + ", bottom = " + bottom + ", left = " + side + " } } })"]);
        else
            Quickshell.execDetached(["hyprctl", "keyword", "general:gaps_out",
                top + " " + side + " " + bottom + " " + side]);
    }

    function setWindowOpacity(alpha: var) {
        const n = Math.max(0, Math.min(1, Number(alpha ?? 1)));
        const s = String(n);
        root.keyword("decoration:active_opacity", s);
        root.keyword("decoration:inactive_opacity", s);
    }

    function setCursor(theme: string, size: int) {
        const t = String(theme || "").trim();
        if (!t.length)
            return;
        const n = size > 0 ? size : 24;
        Quickshell.execDetached([
            Paths.script("cursor-apply.sh"),
            t, String(n)
        ]);
    }

    function syncInput(path: string, value: var) {
        const p = String(path || "");
        const input = Config.input || {};
        if (p === "input.kbLayout")
            root.keyword("input:kb_layout", String(value || input.kbLayout || "us"));
        else if (p === "input.kbVariant")
            root.keyword("input:kb_variant", String(value ?? input.kbVariant ?? ""));
        else if (p === "input.repeatRate")
            root.keyword("input:repeat_rate", String(Math.round(Number(value ?? input.repeatRate ?? 25))));
        else if (p === "input.repeatDelay")
            root.keyword("input:repeat_delay", String(Math.round(Number(value ?? input.repeatDelay ?? 600))));
        else if (p === "input.numlockOnBoot")
            root.keyword("input:numlock_by_default", value ? "true" : "false");
        else if (p === "input.mouseSensitivity") {
            const n = Math.max(-1, Math.min(1, Number(value ?? input.mouseSensitivity ?? 0)));
            root.keyword("input:sensitivity", n.toFixed(2));
        }
    }

    function syncAppearance(path: string, value: var) {
        const p = String(path || "");
        if (p === "input.kbLayout" || p === "input.kbVariant" || p === "input.repeatRate"
                || p === "input.repeatDelay" || p === "input.numlockOnBoot"
                || p === "input.mouseSensitivity") {
            root.syncInput(p, value);
            return;
        }
        const win = (p === "windows" && value && typeof value === "object")
            ? value : (Config.windows || {});
        const design = (p === "design" && value && typeof value === "object")
            ? value : (Config.design || {});
        if (p === "windows.gapsIn")
            root.keyword("general:gaps_in", String(value ?? win.gapsIn ?? 6));
        else if (p === "windows.gapsOut" || p === "windows.gapsVertical")
            root.setGapsOut(Config.windows, HideUi.pendingGaps || { [p.slice(8)]: value });
        else if (p === "windows.opacity")
            root.setWindowOpacity(value ?? win.opacity ?? 1);
        else if (p === "windows") {
            root.keyword("general:gaps_in", String(win.gapsIn ?? 6));
            root.setGapsOut(win);
            root.setWindowOpacity(win.opacity ?? 1);
        } else if (p === "design.cornerRounding") {
            const r = value ?? design.cornerRounding ?? 1;
            root.keyword("decoration:rounding", String(Math.floor(16 * r)));
        } else if (p === "design.cursorTheme" || p === "design.cursorSize") {
            const theme = p === "design.cursorTheme"
                ? String(value || design.cursorTheme || "")
                : String(design.cursorTheme || "");
            const size = p === "design.cursorSize"
                ? (value || 28) : (design.cursorSize ?? 28);
            root.setCursor(theme, size);
        } else if (p === "design") {
            const r = design.cornerRounding ?? 1;
            root.keyword("decoration:rounding", String(Math.floor(16 * r)));
            root.setCursor(String(design.cursorTheme || ""), design.cursorSize ?? 28);
        }
    }

    // [{ id, name, comment, previews: { arrow, hand, text, busy } }]
    property var cursorThemes: []

    function refreshCursorThemes() {
        cursorProc.running = false;
        Qt.callLater(() => {
            cursorProc.running = true;
        });
    }

    function focusedMonitorName(): string {
        void root.focusedWorkspace;
        void root.monitors;
        try {
            const fm = Hyprland.focusedMonitor;
            if (fm && fm.name)
                return String(fm.name);
        } catch (e) {
        }
        const fw = root.focusedWorkspace;
        const wm = fw ? fw.monitor : null;
        if (typeof wm === "string")
            return wm;
        if (wm && wm.name)
            return String(wm.name);
        return "";
    }

    function monitorForScreen(screen: var): var {
        if (!screen)
            return null;
        try {
            const hit = Hyprland.monitorFor(screen);
            if (hit)
                return hit;
        } catch (e) {
        }
        const list = Hyprland.monitors?.values ?? Hyprland.monitors ?? [];
        for (let i = 0; i < list.length; i++) {
            const m = list[i];
            if (!m)
                continue;
            if (m.name && screen.name && m.name === screen.name)
                return m;
            if (m.description && screen.name && String(m.description).indexOf(screen.name) !== -1)
                return m;
        }
        return null;
    }

    function monitorDescription(screen: var): string {
        void root.monitors;
        void root.monitorGen;
        const m = root.monitorForScreen(screen);
        return m ? String(m.description || "") : "";
    }

    function _sortedMonitors(): var {
        const list = Hyprland.monitors?.values ?? [];
        const out = [];
        for (let i = 0; i < list.length; i++)
            out.push(list[i]);
        out.sort((a, b) => (a.x ?? 0) - (b.x ?? 0));
        return out;
    }

    function _screenIndex(screen: var): int {
        if (!screen)
            return -1;
        const mon = root.monitorForScreen(screen);
        if (mon) {
            const mons = root._sortedMonitors();
            for (let i = 0; i < mons.length; i++) {
                if (mons[i].name === mon.name)
                    return i;
            }
        }
        const raw = Quickshell.screens?.values ?? Quickshell.screens ?? [];
        const screens = [];
        for (let i = 0; i < raw.length; i++) {
            if (raw[i])
                screens.push(raw[i]);
        }
        screens.sort((a, b) => (a.x ?? 0) - (b.x ?? 0));
        for (let i = 0; i < screens.length; i++) {
            const s = screens[i];
            if (s === screen || (s.name && screen.name && s.name === screen.name))
                return i;
        }
        return -1;
    }

    function reservedRange(screen: var): var {
        const mode = Config.monitors?.workspaceMode || "dynamic";
        if (mode !== "fixed")
            return null;
        return root._rangeForIndex(root._screenIndex(screen));
    }

    function _onMonitor(ws: var, mon: var): bool {
        if (!ws || !mon)
            return false;
        let name = "";
        const wm = ws.monitor;
        if (typeof wm === "string")
            name = wm;
        else if (wm && wm.name)
            name = String(wm.name);
        if (!name.length) {
            const ipc = ws.lastIpcObject || ({});
            name = String(ipc.monitor || "");
        }
        if (!name.length)
            return false;
        return name === mon.name;
    }

    function workspaceById(id: int): var {
        const raw = Hyprland.workspaces?.values ?? [];
        for (let i = 0; i < raw.length; i++) {
            if (raw[i] && Number(raw[i].id) === id)
                return raw[i];
        }
        return null;
    }

    function isActiveOnScreen(screen: var, id: int): bool {
        const mon = root.monitorForScreen(screen);
        if (!mon)
            return false;
        const aw = mon.activeWorkspace ?? mon.lastIpcObject?.activeWorkspace;
        if (aw && Number(aw.id ?? aw) === id)
            return true;
        const fw = Hyprland.focusedWorkspace;
        if (fw && Number(fw.id) === id && root._onMonitor(fw, mon))
            return true;
        return false;
    }

    function refreshToplevels() {
        try {
            Hyprland.refreshToplevels();
        } catch (e) {
            Logger.warn("Hypr", "refreshToplevels: " + e);
        }
        if (!clientsProc.running) {
            root._openedSince = ({});
            clientsProc.running = true;
        }
    }
    // Windows opened while `hyprctl clients` runs may miss its answer.
    property var _openedSince: ({})

    function _liveEvent(event: var) {
        const name = String(event && event.name || "");
        if (name !== "openwindow" && name !== "closewindow")
            return;
        const key = root._addrKey(String(event.data || "").split(",")[0]);
        if (!key.length)
            return;
        if (clientsProc.running) {
            const o = Object.assign({}, root._openedSince);
            if (name === "openwindow")
                o[key] = true;
            else
                delete o[key];
            root._openedSince = o;
        }
        if (!root._live)
            return;
        const next = Object.assign({}, root._live);
        if (name === "openwindow")
            next[key] = true;
        else
            delete next[key];
        root._live = next;
        if (name === "closewindow")
            liveSettle.restart();
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) { root._liveEvent(event); }
    }

    // A close can come in a burst (Steam quits several windows at once).
    Timer {
        id: liveSettle
        interval: Motion.mediumMs
        onTriggered: root.refreshToplevels()
    }

    Process {
        id: clientsProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(this.text || "[]");
                    if (!Array.isArray(list))
                        return;
                    const live = {};
                    for (const c of list)
                        live[root._addrKey(c && c.address)] = true;
                    for (const k in root._openedSince)
                        live[k] = true;
                    root._live = live;
                } catch (e) {
                    Logger.warn("Hypr", "clients: " + e);
                }
            }
        }
    }

    function _workspaceHasWindows(id: int): bool {
        const n = Number(id);
        if (n <= 0)
            return false;
        const list = Hyprland.toplevels?.values ?? [];
        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            if (!t || !t.workspace || Number(t.workspace.id) !== n)
                continue;
            const ipc = t.lastIpcObject || ({});
            if (ipc.hidden === true || ipc.mapped === false)
                continue;
            if (wins.isShellChrome(t))
                continue;
            return true;
        }
        return false;
    }

    function workspaceIdsFor(screen: var): var {
        void root.workspaces;
        void root.monitors;
        void root.toplevels;
        void root.focusedWorkspace;
        void Quickshell.screens;
        void Config.monitors;
        const seen = ({});
        const shown = [];
        function add(id) {
            const n = Number(id);
            if (n <= 0 || seen[n])
                return;
            seen[n] = true;
            shown.push(n);
        }
        const mon = root.monitorForScreen(screen);
        const mode = Config.monitors?.workspaceMode || "dynamic";
        const range = root.reservedRange(screen);
        if (range)
            add(range.from);
        const raw = Hyprland.workspaces?.values ?? [];
        for (let i = 0; i < raw.length; i++) {
            const ws = raw[i];
            if (!ws || Number(ws.id) <= 0)
                continue;
            if (!mon || !root._onMonitor(ws, mon))
                continue;
            const id = Number(ws.id);
            if (mode === "fixed" && range && (id < range.from || id > range.to))
                continue;
            if (root.isActiveOnScreen(screen, id) || root._workspaceHasWindows(id))
                add(id);
        }
        if (mon) {
            const aw = mon.activeWorkspace ?? mon.lastIpcObject?.activeWorkspace;
            const awId = Number(aw && aw.id !== undefined ? aw.id : aw);
            if (awId > 0 && !(mode === "fixed" && range && (awId < range.from || awId > range.to)))
                add(awId);
        }
        if (shown.length === 0) {
            const fw = Hyprland.focusedWorkspace;
            const fwId = Number(fw && fw.id);
            if (fwId > 0 && mon && root._onMonitor(fw, mon))
                add(fwId);
        }
        shown.sort((a, b) => a - b);
        return shown;
    }

    readonly property int monitorCount: {
        void root.monitors;
        return (root.monitors?.values ?? []).length;
    }

    onMonitorCountChanged: root.refreshMonitorDump()

    Component.onCompleted: {
        root.refreshToplevels();
        root.refreshMonitorDump();
    }

    Process {
        id: cursorProc
        running: false
        command: [Paths.script("cursor-themes.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                // cursor-themes.sh: one JSON line per theme, with previews.
                const out = [];
                for (const line of this.text.split("\n")) {
                    try {
                        if (line.trim().length)
                            out.push(JSON.parse(line));
                    } catch (e) {}
                }
                root.cursorThemes = out;
            }
        }
    }
}
