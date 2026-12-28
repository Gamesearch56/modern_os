// This user's XDG trash. Emptying it never touches another trash. What
// belongs to another account needs the password (files-trash-admin.py).
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    property var items: []
    property bool busy: false
    // Move, restore, and empty. Listing the trash is not one of these.
    readonly property bool working: !!(root._job && root._job.kind === "mutate")
    property var _queue: []
    property string _out: ""

    signal changed()
    signal failed(string reason)

    function refresh() {
        root._enqueue(["list"], "list");
    }

    function move(paths: var) {
        const list = [];
        const rows = paths || [];
        for (let i = 0; i < rows.length; i++) {
            if (rows[i])
                list.push(String(rows[i]));
        }
        if (list.length)
            root._enqueue(["move"].concat(list), "mutate");
    }

    function restore(name: string) {
        root._enqueue(["restore", name], "mutate");
    }

    function empty() {
        root._enqueue(["empty"], "mutate");
    }

    function _enqueue(args: var, kind: string) {
        const q = root._queue.slice();
        q.push({ args: args, kind: kind });
        root._queue = q;
        root._pump();
    }

    function _pump() {
        if (proc.running || !root._queue.length)
            return;
        const q = root._queue.slice();
        const job = q.shift();
        root._queue = q;
        root._job = job;
        root._out = "";
        root._err = "";
        root.busy = true;
        proc.command = [Paths.script("files-trash.sh")].concat(job.args);
        proc.running = true;
    }

    property var _job: null
    property string _err: ""

    Process {
        id: proc
        running: false
        stdout: StdioCollector {
            id: outBuf
            onStreamFinished: root._out = String(this.text || "")
        }
        stderr: SplitParser {
            onRead: (line) => { root._err = FilesProgress.take("trash", line, root._err); }
        }
        onExited: (code) => {
            const job = root._job;
            const kind = job ? job.kind : "";
            root._job = null;
            root.busy = false;
            const out = String(outBuf.text || root._out || "");
            const halted = FilesProgress.stopped(out);
            if (kind === "mutate")
                FilesProgress.finish("trash");
            let info = null;
            try { info = JSON.parse(out || ""); } catch (e) { info = null; }
            if (halted) {
                root.refresh();
                Files.refresh();
                root._pump();
                return;
            }
            const moved = !!(info && (info.ok === true || info.path));
            if (code !== 0 && !moved) {
                const why = String(root._err || "").trim();
                root.failed(why || "refused");
            }
            if (job && job.kind === "list" && code === 0) {
                try {
                    root.items = JSON.parse(out || "[]");
                } catch (e) {
                    root.items = [];
                }
            } else if (job && job.kind === "mutate" && (code === 0 || moved)) {
                if (job.args && String(job.args[0] || "") === "move")
                    FilesPlaces.drop(job.args.slice(1));
                FilesUndo.noteTrash(job.args, out);
                if (info && info.left && info.left.length)
                    root._askAdmin(info.left);
                root.changed();
                root.refresh();
            }
            root._pump();
        }
    }

    function _askAdmin(roots: var) {
        if (admin.running)
            return;
        Notifications.toast(I18n.t("files.emptyAdmin"), I18n.t("files.emptyAdminBody"));
        admin.command = ["pkexec", Paths.script("files-trash-admin.py")].concat(roots);
        admin.running = true;
    }

    Process {
        id: admin
        stderr: SplitParser {
            onRead: (line) => Logger.warn("FilesTrash", line)
        }
        onExited: (code) => {
            // 126: the password dialog was closed. Nothing went wrong then.
            if (code !== 0 && code !== 126)
                root.failed("trashLeft");
            root.changed();
            root.refresh();
        }
    }

    Connections {
        target: FilesProgress
        function onCancel(who: string) {
            if (who === "trash")
                FilesProgress.stop(proc);
        }
    }
}
