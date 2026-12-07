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
    // part, StartupWMClass and the program's file name.
    function _hints(stem: string, entry: var): var {
        const out = [stem.toLowerCase(), stem.split(".").pop().toLowerCase()];
        const e = entry || DesktopEntries.byId(stem);
        if (e && e.startupClass)
            out.push(String(e.startupClass).toLowerCase());
        const cmd = e && e.command ? e.command : [];
        if (cmd.length) {
            const exe = String(cmd[0] === "env" || cmd[0] === "flatpak" ? cmd[cmd.length - 1] : cmd[0]).split("/").pop();
            if (exe.length)
                out.push(exe.toLowerCase());
        }
        return out.filter((h, i) => h.length && out.indexOf(h) === i);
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
        const already = Hypr.toplevelList.some(t => Hypr.matchesDesktopClass(t, stem));
        root.pending = root.pending.concat([{
            id: stem,
            name: String((e && e.name) || stem),
            icon: String((e && e.icon) || "application-x-executable"),
            hints: root._hints(stem, e),
            source: source,
            since: Date.now(),
            slow: false,
            giveUp: already ? Motion.launchFocusMs : Motion.launchGiveUpMs,
            already: already
        }]);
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
        if (!root.busy) {
            tick.stop();
            Quickshell.execDetached([Paths.script("cursor-busy.sh"), "restore"]);
        }
    }

    function _classOf(t: var): string {
        const ipc = t.lastIpcObject || ({});
        return String((t.wayland ? t.wayland.appId : "") || ipc.class || ipc.initialClass || "");
    }

    function _windowOpened(address: string, cls: string, title: string) {
        for (const p of root.pending) {
            if (root._ours(p, cls, address, title)) {
                root.end(p.id, address);
                return;
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event && event.name === "openwindow")
                fill.restart();
            if (!root.busy || !event)
                return;
            const data = String(event.data || "");
            if (event.name === "openwindow") {
                const parts = data.split(",");
                root._windowOpened("0x" + parts[0].replace(/^0x/, ""), parts[2] || "", parts.slice(3).join(","));
            } else if (event.name === "activewindowv2" && data.length) {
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
                if (now - p.since >= p.giveUp) {
                    Qt.callLater(root.end, p.id, "");
                    keep.push(p);
                    continue;
                }
                if (!p.slow && !p.already && now - p.since >= Motion.launchSlowMs) {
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
