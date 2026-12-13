// Taskmanager figures: runs scripts/lib/taskmgr.py while `watching` and
// keeps the last minute of each graph. Read-only; it never ends anything.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"
import "taskmgrModel.js" as Model

Singleton {
    id: root

    property bool watching: false
    // The latest sample (see taskmgr.py); {} before the first.
    property var now: ({})
    readonly property bool ready: (root.now.ramTotal || 0) > 0
    readonly property var procs: root.now.procs || []
    // One value a second, oldest first, at most Model.HISTORY.
    property var cpu: []
    property var ram: []
    property var gpu: []
    property var diskRead: []
    property var diskWrite: []
    property var netDown: []
    property var netUp: []

    function _take(s: var) {
        root.now = s;
        root.cpu = Model.push(root.cpu, s.cpu);
        root.ram = Model.push(root.ram, s.ramTotal > 0 ? 100 * s.ramUsed / s.ramTotal : 0);
        root.gpu = Model.push(root.gpu, Math.max(0, s.gpu));
        root.diskRead = Model.push(root.diskRead, s.diskRead);
        root.diskWrite = Model.push(root.diskWrite, s.diskWrite);
        root.netDown = Model.push(root.netDown, s.netDown);
        root.netUp = Model.push(root.netUp, s.netUp);
    }

    Process {
        running: root.watching
        command: ["python3", Paths.script("lib/taskmgr.py"), "1"]
        stdout: SplitParser {
            onRead: (line) => {
                let s = null;
                try {
                    s = JSON.parse(line);
                } catch (e) {
                    Logger.warn("TaskManagerStats", "bad sample: " + String(e));
                }
                if (s && typeof s === "object")
                    root._take(s);
            }
        }
    }
}
