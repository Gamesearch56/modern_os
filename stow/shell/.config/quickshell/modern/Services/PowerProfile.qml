// Power profile (power-profiles-daemon): power saver, balanced,
// performance. The quick tile cycles them; hidden without the daemon.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    property bool available: false
    property string current: ""
    // In the order the tile cycles through, only what this computer offers.
    property var profiles: []

    readonly property var _order: ["power-saver", "balanced", "performance"]

    function refresh() {
        if (!list.running)
            list.running = true;
    }

    function setProfile(profile: string) {
        if (root.profiles.indexOf(profile) === -1)
            return;
        root.current = profile;
        setter.command = ["powerprofilesctl", "set", profile];
        setter.running = true;
    }

    function cycle() {
        const p = root.profiles;
        if (!p.length)
            return;
        const i = p.indexOf(root.current);
        root.setProfile(p[(i + 1) % p.length]);
    }

    // `powerprofilesctl list`: "* balanced:" marks the one in use.
    function _parse(text: string) {
        const found = [];
        let cur = "";
        for (const line of String(text || "").split("\n")) {
            const m = /^(\*?)\s*([a-z-]+):\s*$/.exec(line);
            if (!m)
                continue;
            found.push(m[2]);
            if (m[1] === "*")
                cur = m[2];
        }
        root.profiles = root._order.filter(p => found.indexOf(p) !== -1);
        root.current = cur;
        root.available = root.profiles.length > 1;
    }

    Process {
        id: list
        command: ["powerprofilesctl", "list"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root._parse(text)
        }
        onExited: code => {
            if (code !== 0)
                root.available = false;
        }
    }

    Process {
        id: setter
        onExited: () => root.refresh()
    }
}
