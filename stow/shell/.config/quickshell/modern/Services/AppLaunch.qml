pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import "../Commons"

// Programs that are opening, from the moment they are started until
// their window is on screen. Every start reports here: the dock, the
// launcher and the shell's other buttons through HyprRaise, shortcuts,
// Files and notifications through modern-launch (`launching begin ID`).
// A start ends when that program's window opens (its class, or what
// HyprAutostart matches to its desktop id), when a running program only
// raises its window (urgent, or its window takes focus), or after
// Motion.launchGiveUpMs (Motion.launchFocusMs if it already had one).
// Another program's window does not end it. The busy cursor follows:
// it is put back when nothing is opening any more.
Singleton {
    id: root

    // [{ id, name, icon, hints, source, since, slow, giveUp, already }]
    property var pending: []
    readonly property bool busy: root.pending.length > 0
    readonly property var ids: root.pending.map(p => p.id)

    // A start began, or one ended with the window on screen (address) or
    // without it (address "").
    signal started(string id)
    signal finished(string id, string address)

    property var _source: ({})

    function _stem(desktopId: string): string {
        return String(desktopId || "").replace(/\.desktop$/i, "");
    }

    // Window classes that count as this program: its id, the id's last
    // part, StartupWMClass and the program's file name. A browser web app
    // (--app=https://drive.proton.me) is its host instead: the window is
    // vivaldi-drive.proton.me__-Default, and the browser's own name would
    // match every browser window.
    function _hints(stem: string, entry: var): var {
        const out = [stem.toLowerCase(), stem.split(".").pop().toLowerCase()];
        const e = entry || DesktopEntries.byId(stem);
        if (e && e.startupClass)
            out.push(String(e.startupClass).toLowerCase());
        const cmd = e && e.command ? e.command : [];
        const app = cmd.map(a => /^--app=(?:[a-z]+:\/\/)?([^\/?#]+)/i.exec(String(a))).find(m => !!m);
        if (app)
            out.push(app[1].toLowerCase());
        else if (cmd.length && String(cmd[0]).split("/").pop() !== "modern") {
            const exe = String(cmd[0] === "env" || cmd[0] === "flatpak" ? cmd[cmd.length - 1] : cmd[0]).split("/").pop();
            if (exe.length)
                out.push(exe.toLowerCase());
        }
        return out.filter((h, i) => h.length && out.indexOf(h) === i);
    }

    // Tray-only programs (KDE Connect's indicator) open no window: a new
    // tray icon (not in `before`) ends their start. Returns its name.
    function _tray(hints: var, before: var): string {
        const norm = s => String(s || "").toLowerCase().replace(/[\s._-]+/g, "");
        for (const it of (Tray.items || [])) {
            for (const n of [norm(it.id), norm(it.title)]) {
                if (n.length < 3 || (before || []).indexOf(n) >= 0)
                    continue;
                for (const h of hints) {
                    const hn = norm(h);
                    if (n === hn || (n.length >= 5 && hn.indexOf(n) >= 0) || (hn.length >= 5 && n.indexOf(hn) >= 0))
                        return n;
                }
            }
        }
        return "";
    }

    function _ours(launch: var, cls: string, address: string, title: string): bool {
        // A ModernOS window inside the shell (Files) carries the shell's
        // class; its title is its desktop id.
        if (String(title || "").toLowerCase() === launch.id.toLowerCase())
            return true;
        const c = String(cls || "").toLowerCase();
        for (const h of launch.hints) {
            if (h === c || (h.length >= 3 && c.length >= 3 && (c.indexOf(h) >= 0 || h.indexOf(c) >= 0)))
                return true;
        }
        const t = address.length ? Hypr.toplevelByAddress(address) : null;
        return !!t && Hypr.matchesDesktopClass(t, launch.id);
    }

    // The user gave up on a slow start: stop the program, drop the pill.
    function stop(desktopId: string) {
        LaunchStop.stop(root._stem(desktopId));
        root.end(desktopId, "");
    }

    // True while this desktop id is opening (bindable through `ids`).
    function opening(desktopId: string): bool {
        return root.ids.indexOf(root._stem(desktopId)) >= 0;
    }

    // Where the next start of `desktopId` came from ("dock"); the dock
    // shows its own bounce, so the launch indicator stays away.
    function note(desktopId: string, source: string) {
        const next = Object.assign({}, root._source);
        next[root._stem(desktopId)] = { source: source, at: Date.now() };
        root._source = next;
    }

    function begin(desktopId: string, entry: var) {
        const stem = root._stem(desktopId);
        if (!stem.length || root.ids.indexOf(stem) >= 0)
            return;
        const e = entry || DesktopEntries.byId(stem);
        const noted = root._source[stem];
        const source = noted && Date.now() - noted.at < Motion.launchGiveUpMs ? noted.source : "other";
        // A program that already has a window usually only brings it
        // forward: wait the shorter focus time and never call it slow.
        const hints = root._hints(stem, e);
        // Its tray icon is up: the program runs, a click only raises it.
        const already = Hypr.toplevelList.some(t => Hypr.matchesDesktopClass(t, stem))
            || root._tray(hints, []).length > 0;
        const fw = Hypr.focusedWorkspace;
        root.pending = root.pending.concat([{
            id: stem,
            name: String((e && e.name) || stem),
            icon: String((e && e.icon) || "application-x-executable"),
            hints: hints,
            trayBefore: (Tray.items || []).map(it => String(it.id || "").toLowerCase().replace(/[\s._-]+/g, "")),
            source: source,
            since: Date.now(),
            slow: false,
            giveUp: already ? Motion.launchFocusMs : Motion.launchGiveUpMs,
            already: already,
            // Where the user started it; the new window opens there.
            workspace: fw ? String(fw.name || fw.id) : ""
        }]);
        // Background apps (mail, chat) have their own placement rules.
        if (!already && !Hypr.isAutostartDesktop(stem))
            LaunchPlacement.place(stem, root.pending[root.pending.length - 1].hints, fw ? String(fw.name || fw.id) : "");
        tick.start();
        root.started(stem);
    }

    function end(desktopId: string, address: string) {
        const stem = root._stem(desktopId);
        if (root.ids.indexOf(stem) < 0)
            return;
        root.pending = root.pending.filter(p => p.id !== stem);
        const next = Object.assign({}, root._source);
        delete next[stem];
        root._source = next;
        root.finished(stem, String(address || ""));
        LaunchPlacement.settle(stem, String(address || "").length > 0);
        if (!root.busy) {
            tick.stop();
            Quickshell.execDetached([Paths.script("cursor-busy.sh"), "restore"]);
        }
    }

    function _classOf(t: var): string {
        const ipc = t.lastIpcObject || ({});
        return String((t.wayland ? t.wayland.appId : "") || ipc.class || ipc.initialClass || "");
    }

    // Programs started recently, with the workspace they were started
    // on: [{ id, hints, workspace, until }].
    property var _homes: []

    // A new window follows focus, so after the user moved on to another
    // workspace or monitor it lands there. Send it back to the workspace
    // the program was started on, without following it. A window that a
    // rule put somewhere else (not the focused workspace) stays put.
    // Kept for Motion.launchHomeMs after the start ends, so a program's
    // later windows (Steam: login, then library) go home too.
    function _sendHome(address: string, cls: string, title: string, workspace: string) {
        const now = Date.now();
        const homes = root._homes.filter(h => h.until > now);
        if (homes.length !== root._homes.length)
            root._homes = homes;
        const home = homes.find(h => root._ours(h, cls, address, title));
        const fw = Hypr.focusedWorkspace;
        if (!home || !workspace.length || workspace === home.workspace)
            return;
        if (!fw || String(fw.name || fw.id) !== workspace)
            return;
        Logger.info("AppLaunch", home.id + " opened on " + workspace + ", moving to " + home.workspace);
        Hypr.moveWindowToWorkspace(address, Number(home.workspace), false);
    }

    function _windowOpened(address: string, cls: string, title: string) {
        for (const p of root.pending) {
            if (root._ours(p, cls, address, title)) {
                // Numbered workspaces only: named and special ones are
                // placed by their own rules. A program that already had a
                // window was only brought forward (Steam from the dock):
                // its windows stay where they are.
                if (!p.already && /^\d+$/.test(p.workspace)) {
                    root._homes = root._homes.filter(h => h.id !== p.id).concat([{
                        id: p.id, hints: p.hints, workspace: p.workspace,
                        until: Date.now() + Motion.launchHomeMs
                    }]);
                }
                root.end(p.id, address);
                return;
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!event)
                return;
            const data = String(event.data || "");
            if (event.name === "openwindow") {
                fill.restart();
                const parts = data.split(",");
                const address = "0x" + parts[0].replace(/^0x/, "");
                const title = parts.slice(3).join(",");
                if (root.busy)
                    root._windowOpened(address, parts[2] || "", title);
                if (root._homes.length)
                    root._sendHome(address, parts[2] || "", title, parts[1] || "");
                return;
            }
            if (!root.busy)
                return;
            if (event.name === "activewindowv2" && data.length) {
                // Its existing window took focus: the start is done.
                const t = Hypr.toplevelByAddress(data);
                if (t)
                    root._windowOpened(data, root._classOf(t), String(t.title || ""));
            } else if (event.name === "urgent") {
                // A single-instance program asked its running window to
                // come forward instead of opening one.
                const t = Hypr.toplevelByAddress(data);
                if (t)
                    root._windowOpened(data, root._classOf(t), String(t.title || ""));
            }
        }
    }

    // A new window's class and title (lastIpcObject) only arrive with a
    // refresh; the dock's running dots read them.
    Timer {
        id: fill
        interval: Motion.durationMedium
        onTriggered: Hypr.refreshToplevels()
    }

    // Marks slow starts, and gives up on one whose window never comes.
    Timer {
        id: tick
        interval: Math.max(250, Motion.launchSlowMs / 4)
        repeat: true
        onTriggered: {
            const now = Date.now();
            let changed = false;
            const keep = [];
            for (const p of root.pending) {
                if (now - p.since >= p.giveUp || root._tray(p.hints, p.trayBefore).length) {
                    Qt.callLater(root.end, p.id, "");
                    keep.push(p);
                    continue;
                }
                if (!p.slow && !p.already && now - p.since >= Motion.launchSlowMs) {
                    LaunchStop.check(p.id);
                    keep.push(Object.assign({}, p, { slow: true }));
                    changed = true;
                } else {
                    keep.push(p);
                }
            }
            if (changed)
                root.pending = keep;
        }
    }

    IpcHandler {
        target: "launching"
        function begin(id: string) { root.begin(id, null); }
        function end(id: string) { root.end(id, ""); }
    }
}
