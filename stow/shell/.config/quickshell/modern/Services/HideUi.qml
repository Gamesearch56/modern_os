pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

// "Hide UI" (keybinds.hideUi, SUPER + X): turns auto-hide on for the bar
// and the dock together, or off for both when both already hide. The
// same switches as Settings → Bar and Settings → Dock.
Singleton {
    id: root

    readonly property bool hidden: BarLayout.autoHide && (DockLayout.autoHide || !DockLayout.enabled)

    function toggle() {
        const on = !root.hidden;
        BarLayout.liveAutoHide = on ? 1 : 0;
        DockLayout.liveAutoHide = on ? 1 : 0;
        ConfigWrite.set("bar.autoHide", on);
        ConfigWrite.set("dock.autoHide", on);
    }

    IpcHandler {
        target: "ui"
        function toggleHidden(): void { root.toggle(); }
    }
}
