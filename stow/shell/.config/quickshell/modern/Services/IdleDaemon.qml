// Applies hypridle.conf from config.json whenever Config reloads.
// Nested idleTimings ints do not always notify; generation does.
pragma Singleton

import Quickshell
import Quickshell.Wayland
import QtQuick
import "../Commons"

Singleton {
    id: root

    readonly property int configGen: Config.generation
    // Shorter waits while a laptop runs on battery (Services/EnergyPolicy).
    readonly property bool battery: EnergyPolicy.onBattery && EnergyPolicy.shortIdle

    onConfigGenChanged: applyWait.restart()
    onBatteryChanged: applyWait.restart()
    Component.onCompleted: {
        applyWait.restart();
        root._undim();
    }

    function _undim() {
        Quickshell.execDetached([Paths.script("brightness.sh"), "undim"]);
    }

    // hypridle (up to 0.1.8) drops its on-resume when an app takes and
    // releases an idle lock meanwhile, and the screen would stay dim. So
    // the shell undims too, also at login: an external monitor keeps the
    // dimmed value over a reboot. The wait is never longer than
    // hypridle's, so this is idle whenever hypridle has dimmed.
    readonly property int dimSec: {
        void root.configGen;
        const sec = Config.general.idleTimings.dimSec;
        return root.battery ? Math.max(1, Math.floor(sec / 2)) : sec;
    }

    IdleMonitor {
        enabled: root.dimSec > 0
        timeout: root.dimSec
        respectInhibitors: false
        onIsIdleChanged: {
            if (!isIdle)
                root._undim();
        }
    }

    Timer {
        id: applyWait
        interval: 300
        onTriggered: Quickshell.execDetached(root.battery
            ? [Paths.script("hypridle-apply.sh"), "--battery"]
            : [Paths.script("hypridle-apply.sh")])
    }
}
