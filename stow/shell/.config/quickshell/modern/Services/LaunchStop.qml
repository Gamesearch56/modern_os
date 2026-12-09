pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

// Stopping a program that takes too long to open: the X on the launch
// pill. scripts/launch-stop.sh decides how (by the program's own name,
// or flatpak kill) and refuses shells and wrappers, so the X only shows
// for a program it can stop (`stoppable[id]`, from a --dry-run).
// Owns: launch-stop.sh runs.
Singleton {
    id: root

    // desktop id -> true when launch-stop.sh can stop it
    property var stoppable: ({})

    function check(desktopId: string) {
        const id = String(desktopId || "");
        if (!id.length || root.stoppable[id] !== undefined)
            return;
        const proc = probe.createObject(root, { desktopId: id });
        proc.running = true;
    }

    function stop(desktopId: string) {
        Logger.info("LaunchStop", "stopping " + desktopId);
        Quickshell.execDetached([Paths.script("launch-stop.sh"), String(desktopId)]);
    }

    Component {
        id: probe
        Process {
            property string desktopId: ""
            command: [Paths.script("launch-stop.sh"), "--dry-run", desktopId]
            onExited: code => {
                const next = Object.assign({}, root.stoppable);
                next[desktopId] = code === 0;
                root.stoppable = next;
                destroy();
            }
        }
    }
}
