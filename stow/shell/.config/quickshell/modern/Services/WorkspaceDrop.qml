pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

// Workspace chips the bar is showing, and which one a dragged window is
// over. Hyprland keeps the pointer during a drag, so the bar cannot see
// the hover itself. The bar publishes chip rectangles; Hyprland writes
// the chip under the cursor back here.
Singleton {
    id: root

    readonly property string _dir: Paths.runtimeHome
    readonly property string _chipsPath: root._dir.length ? root._dir + "/modern-workspace-chips" : ""
    readonly property string _dropPath: root._dir.length ? root._dir + "/modern-workspace-drop" : ""

    property var _byScreen: ({})
    property int _dropMisses: 0
    property int hoverId: 0
    property bool hoverAdd: false
    property real hoverX: 0
    property real hoverY: 0
    property real hoverW: 0
    property real hoverH: 0

    function publish(screenName: string, chips: var) {
        const key = String(screenName || "");
        if (!key.length)
            return;
        const next = Object.assign({}, root._byScreen);
        next[key] = chips || [];
        root._byScreen = next;
        root._writeChips();
    }

    function _writeChips() {
        if (!chipsFile.path.length)
            return;
        const lines = [];
        const all = root._byScreen || ({});
        for (const key in all) {
            const rows = all[key] || [];
            for (let i = 0; i < rows.length; i++) {
                const c = rows[i];
                if (!c)
                    continue;
                lines.push([
                    Math.round(Number(c.id) || 0),
                    Math.round(Number(c.x) || 0),
                    Math.round(Number(c.y) || 0),
                    Math.round(Number(c.w) || 0),
                    Math.round(Number(c.h) || 0),
                    c.current ? 1 : 0,
                    c.add ? 1 : 0
                ].join(" "));
            }
        }
        chipsFile.setText(lines.join("\n") + (lines.length ? "\n" : ""));
    }

    function _applyDrop(text: string) {
        const parts = String(text || "").trim().split(/\s+/);
        const id = Number(parts[0]) || 0;
        root.hoverId = id > 0 ? id : 0;
        root.hoverAdd = parts[1] === "1" && root.hoverId > 0;
        root.hoverX = Number(parts[2]) || 0;
        root.hoverY = Number(parts[3]) || 0;
        root.hoverW = Number(parts[4]) || 0;
        root.hoverH = Number(parts[5]) || 0;
    }

    FileView {
        id: chipsFile
        path: root._chipsPath
        printErrors: false
    }

    FileView {
        id: dropFile
        path: root._dropPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root._dropMisses = 0;
            root._applyDrop(text());
        }
        onLoadFailed: (error) => {
            // Atomic replace reports the file missing between unlink and rename.
            if (error === FileViewError.FileNotFound && root._dropMisses < 8) {
                root._dropMisses++;
                Qt.callLater(() => dropFile.reload());
                return;
            }
            root._applyDrop("");
        }
    }
}
