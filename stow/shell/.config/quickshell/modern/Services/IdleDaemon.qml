// Applies hypridle.conf from config.json whenever Config reloads.
// Nested idleTimings ints do not always notify; generation does.
pragma Singleton

import Quickshell
import QtQuick
import "../Commons"

Singleton {
    id: root

    readonly property int configGen: Config.generation
    // Shorter waits while a laptop runs on battery (Services/EnergyPolicy).
    readonly property bool battery: EnergyPolicy.onBattery && EnergyPolicy.shortIdle

    onConfigGenChanged: applyWait.restart()
    onBatteryChanged: applyWait.restart()
    Component.onCompleted: applyWait.restart()

    Timer {
        id: applyWait
        interval: 300
        onTriggered: Quickshell.execDetached(root.battery
            ? [Paths.script("hypridle-apply.sh"), "--battery"]
            : [Paths.script("hypridle-apply.sh")])
    }
}
