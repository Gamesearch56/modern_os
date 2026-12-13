// Proton builds on this computer (scripts/proton-list.sh), for the
// Proton choice under Settings → Gaming. Battle.net (scripts/battlenet)
// starts with the chosen one, gaming.proton; empty is automatic.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    // [{ path, name, kind: steam | ge | modern | custom }]
    property var builds: []
    property bool loaded: false
    readonly property string chosen: String(Config.gaming.proton || "")

    function refresh() {
        if (!list.running)
            list.running = true;
    }

    Process {
        id: list
        command: [Paths.script("proton-list.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text || "[]");
                    root.builds = Array.isArray(d) ? d : [];
                } catch (e) {
                    root.builds = [];
                }
                root.loaded = true;
            }
        }
    }
}
