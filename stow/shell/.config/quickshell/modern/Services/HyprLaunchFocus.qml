// Follows a launch to the app's existing window. A single-instance app
// (Steam, Discord, ...) started again does not open a window; it asks
// its running one to activate. Hyprland only marks that request urgent,
// so the workspace chip turned red while the user stayed where they were.
// Only an urgent window that matches the app just started is followed;
// any other urgent request keeps its red chip.
import Quickshell
import Quickshell.Hyprland
import QtQuick
import "../Commons"

Item {
    id: root

    property var windows: null
    property var _hints: []

    Timer {
        id: armed
        interval: Math.max(Motion.launchFocusMs, 1)
        onTriggered: root._hints = []
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!root._hints.length || !event || event.name !== "urgent")
                return;
            root._follow(String(event.data || ""));
        }
    }

    function expect(hints: var) {
        const out = [];
        const list = hints || [];
        for (let i = 0; i < list.length; i++) {
            const n = String(list[i] || "").replace(/\.desktop$/i, "").trim();
            if (n.length)
                out.push(n);
        }
        root._hints = out;
        if (out.length)
            armed.restart();
        else
            armed.stop();
    }

    function _follow(address: string) {
        const win = root.windows;
        if (!win || !address.length)
            return;
        const t = win.toplevelByAddress(address);
        if (!t)
            return;
        for (let i = 0; i < root._hints.length; i++) {
            if (win.autostart.matchesDesktop(t, root._hints[i])) {
                root._hints = [];
                armed.stop();
                // activateWindow brings a window parked on
                // special:background here instead of opening that
                // workspace with every other parked app.
                win.activateWindow(address);
                return;
            }
        }
    }
}
