pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"
import "hideGaps.js" as HideGaps

// "Hide UI" (keybinds.hideUi, SUPER + X): turns auto-hide on for the bar
// and the dock together, or off for both when both already hide. The
// same switches as Settings → Bar and Settings → Dock. The gaps to the
// screen edges (Settings → Design → Windows) go to 0 with it and come back
// with it; windows.gapsShown keeps [sides, top and bottom] meanwhile, so
// they survive a restart.
Singleton {
    id: root

    readonly property bool hidden: BarLayout.autoHide && (DockLayout.autoHide || !DockLayout.enabled)

    // { gapsOut, gapsVertical, shown } just asked for, until the config
    // file has it: a second press, and the Hyprland sync after each single
    // write, must not read the old values in between.
    property var pendingGaps: null

    function _saved(): var {
        const w = Config.windows || {};
        const side = Number(w.gapsOut ?? 10);
        return ({ gapsOut: side, gapsVertical: Number(w.gapsVertical ?? side), shown: w.gapsShown || [] });
    }

    function _toggleGaps(hide: bool) {
        const now = root.pendingGaps || root._saved();
        const next = HideGaps.next(now, hide);
        if (!next)
            return;
        root.pendingGaps = next;
        Hypr.setGapsOut(Config.windows, next);
        // The old values first: a cut-off write then loses nothing.
        ConfigWrite.set("windows.gapsShown", next.shown);
        ConfigWrite.set("windows.gapsOut", next.gapsOut);
        ConfigWrite.set("windows.gapsVertical", next.gapsVertical);
    }

    Connections {
        target: Config
        function onGenerationChanged() {
            const want = root.pendingGaps;
            if (!want)
                return;
            const is = root._saved();
            if (!ConfigWrite.writing || (is.gapsOut === want.gapsOut && is.gapsVertical === want.gapsVertical
                    && is.shown.length === want.shown.length))
                root.pendingGaps = null;
        }
    }

    function toggle() {
        const on = !root.hidden;
        root._toggleGaps(on);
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
