// Queues files-ops.sh so one listing cannot overlap a rename.
import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Item {
    id: root

    signal done(string kind, int code, string out, string err)

    property var _queue: []
    property var _job: null
    // Listings are dropped when the folder changes. A rename already
    // running is left alone.
    property int _epoch: 0
    // The exit of a listing we just stopped must not finish the next one.
    property bool _stopping: false
    // proc.running reads false until the process has actually started, so
    // two jobs queued back to back would both launch into the same Process
    // and the first one would be lost.
    property bool _busy: false
    property string _err: ""
    // A copy, move, or delete. Listings stay out of this so a fast
    // folder open does not flash the bar.
    readonly property bool mutating: {
        void root._queue;
        void root._job;
        if (root._job && root._job.kind === "mutate")
            return true;
        const q = root._queue || [];
        for (let i = 0; i < q.length; i++) {
            if (q[i] && q[i].kind === "mutate")
                return true;
        }
        return false;
    }

    function cancelLists() {
        root._epoch += 1;
        const kept = [];
        const q = root._queue;
        for (let i = 0; i < q.length; i++) {
            if (q[i].kind !== "list")
                kept.push(q[i]);
        }
        root._queue = kept;
        if (!(root._job && root._job.kind === "list"))
            return;
        root._job = null;
        // Not started yet: let it run out. Its result has no job and is dropped.
        if (!proc.running)
            return;
        root._stopping = true;
        proc.running = false;
    }

    function enqueue(args: var, kind: string) {
        const q = root._queue.slice();
        q.push({ args: args, kind: kind, epoch: kind === "list" ? root._epoch : 0 });
        root._queue = q;
        root._pump();
    }

    function _pump() {
        if (root._busy || root._stopping || !root._queue.length)
            return;
        const q = root._queue.slice();
        root._job = q.shift();
        root._queue = q;
        root._busy = true;
        root._err = "";
        proc.command = [Paths.script("files-ops.sh")].concat(root._job.args);
        proc.running = true;
    }

    function _finish(code: int, out: string, err: string) {
        const job = root._job;
        root._job = null;
        const stale = job && job.kind === "list" && job.epoch !== root._epoch;
        if (job && !stale)
            root.done(job.kind, code, out, err);
        root._pump();
    }

    Process {
        id: proc
        running: false
        stdout: StdioCollector { id: outBuf }
        stderr: SplitParser {
            onRead: (line) => { root._err = FilesProgress.take("ops", line, root._err); }
        }
        onExited: (code) => {
            root._busy = false;
            const kind = root._job ? root._job.kind : "";
            if (root._stopping) {
                root._stopping = false;
                if (kind === "mutate")
                    FilesProgress.finish("ops");
                root._pump();
                return;
            }
            root._finish(code, String(outBuf.text || ""), root._err.trim());
            if (kind === "mutate")
                FilesProgress.finish("ops");
        }
    }

    Connections {
        target: FilesProgress
        function onCancel(who: string) {
            if (who === "ops")
                FilesProgress.stop(proc);
        }
    }
}
