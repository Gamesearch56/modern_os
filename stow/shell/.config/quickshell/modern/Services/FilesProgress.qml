// Long copy / move / trash. The card opens only once the remaining
// time is over eight seconds. Closing it leaves the work on the bar.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    property bool active: false
    property bool card: false
    property bool dismissed: false
    property bool halt: false
    property string owner: ""
    property string name: ""
    property string dest: ""
    property real done: 0
    property real total: 0
    property int eta: 0
    // A copy this large is slow even on a fast disk, so the card can open
    // before the first sample. Slower disks are measured after that.
    readonly property real _fast: 200 * 1024 * 1024
    readonly property int _reveal: 8
    property real _t0: 0
    property real _b0: -1

    signal cancel(string who)

    function take(who: string, line: string, err: string): string {
        const text = String(line || "");
        if (text.indexOf("@ ") === 0) {
            root.feed(who, text.slice(2));
            return err;
        }
        const bit = text.trim();
        if (!bit.length)
            return err;
        return err.length > 0 ? err + "\n" + bit : bit;
    }

    function stopped(out: string): bool {
        try {
            const info = JSON.parse(String(out || ""));
            if (info && info.cancelled === true)
                return true;
            if (info && (info.ok === true || info.path))
                return false;
        } catch (e) {}
        return root.halt;
    }

    function feed(who: string, raw: string) {
        if (root.owner.length > 0 && root.owner !== who)
            return;
        let info = null;
        try { info = JSON.parse(String(raw || "")); } catch (e) { return; }
        if (!info)
            return;
        if (root.owner !== who) {
            root.owner = who;
            root.dismissed = false;
            root.card = false;
            root._t0 = 0;
            root._b0 = -1;
        }
        root.active = true;
        root.name = String(info.name || "");
        root.dest = root._pretty(String(info.dest || ""));
        root.done = Number(info.done) || 0;
        root.total = Number(info.total) || 0;
        root._estimate();
    }

    function _pretty(path: string): string {
        const home = Paths.home;
        if (home.length > 0 && (path === home || path.indexOf(home + "/") === 0))
            return "~" + path.slice(home.length);
        return path;
    }

    function _estimate() {
        const left = Math.max(0, root.total - root.done);
        const now = Date.now();
        if (root._t0 <= 0) {
            root._t0 = now;
            root._b0 = root.done;
        }
        const dt = (now - root._t0) / 1000;
        const gained = root.done - root._b0;
        const remain = dt >= 0.4 && gained > 0 ? left / (gained / dt) : left / root._fast;
        root.eta = Math.max(0, Math.ceil(remain));
        if (!root.dismissed && remain > root._reveal)
            root.card = true;
    }

    function dismiss() {
        root.dismissed = true;
        root.card = false;
    }

    function requestCancel() {
        if (!root.owner.length)
            return;
        root.halt = true;
        cancelFile.setText("1\n");
        root.cancel(root.owner);
    }

    function finish(who: string) {
        if (root.owner !== who)
            return;
        root.active = false;
        root.card = false;
        root.dismissed = false;
        root.halt = false;
        root.owner = "";
        root.done = 0;
        root.total = 0;
        root.eta = 0;
        root._t0 = 0;
        root._b0 = -1;
        cancelFile.setText("");
    }

    function stop(proc: var) {
        if (proc && proc.running && typeof proc.signal === "function")
            proc.signal(15);
    }

    FileView {
        id: cancelFile
        path: Paths.runtimeHome + "/modern-files-cancel"
        blockLoading: true
        printErrors: false
    }
}
