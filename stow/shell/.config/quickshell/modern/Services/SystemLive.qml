pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

// Settings → Overview's live details (scripts/lib/hw_live.py): clock,
// CPU and GPU temperature, GPU memory and power, RAM and swap, disk read
// and write, network down and up, load. Runs only while the page is
// open; the control panel keeps SystemStats.
Singleton {
    id: root

    property int watchers: 0
    property var v: ({})
    readonly property bool ready: root.v.ramTotal > 0

    function watch(on: bool) {
        root.watchers = Math.max(0, root.watchers + (on ? 1 : -1));
    }

    Process {
        running: root.watchers > 0
        command: ["python3", Paths.script("lib/hw_live.py"), "2"]
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    root.v = JSON.parse(line);
                } catch (e) {}
            }
        }
        onRunningChanged: {
            if (!running)
                root.v = ({});
        }
    }
}
