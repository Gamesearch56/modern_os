// On battery vs on mains power (laptops only). Unplugging switches to
// power saving, dims the screen a little and halves the idle waits;
// plugging back in undoes what this changed. Each part is a switch in
// Settings → Energy: power.batterySaver, batteryDim, batteryIdle.
pragma Singleton

import Quickshell
import QtQuick
import "../Commons"

Singleton {
    id: root

    readonly property bool onBattery: Battery.hasBattery && Battery.onBattery
    readonly property bool saver: Config.power.batterySaver !== false
    readonly property bool dim: Config.power.batteryDim !== false
    readonly property bool shortIdle: Config.power.batteryIdle !== false

    // What was there before this changed it, to put back on mains power.
    property string _prevProfile: ""
    property int _prevBright: -1
    property int _setBright: -1

    Component.onCompleted: Battery.watch()

    // A desktop has no battery: stop asking after the first readings.
    Timer {
        interval: Motion.processWatchMs * 2
        running: true
        onTriggered: {
            if (!Battery.hasBattery)
                Battery.unwatch();
        }
    }

    onOnBatteryChanged: root._apply()
    onSaverChanged: root._apply()
    onDimChanged: root._apply()

    function _apply() {
        root._profile();
        root._brightness();
    }

    function _profile() {
        if (!PowerProfile.available)
            return;
        if (root.onBattery && root.saver) {
            if (PowerProfile.current !== "power-saver" && !root._prevProfile.length) {
                root._prevProfile = PowerProfile.current || "balanced";
                PowerProfile.setProfile("power-saver");
            }
            return;
        }
        // Only undo our own change; a mode picked meanwhile stays.
        if (root._prevProfile.length) {
            if (PowerProfile.current === "power-saver")
                PowerProfile.setProfile(root._prevProfile);
            root._prevProfile = "";
        }
    }

    function _brightness() {
        if (!Brightness.available)
            return;
        if (root.onBattery && root.dim) {
            if (root._prevBright < 0) {
                root._prevBright = Brightness.percent;
                root._setBright = Math.max(10, Math.round(Brightness.percent * 0.7));
                Brightness.setPercent(root._setBright);
            }
            return;
        }
        if (root._prevBright >= 0) {
            // Moved by hand while unplugged: leave it where it is.
            if (Brightness.percent === root._setBright)
                Brightness.setPercent(root._prevBright);
            root._prevBright = -1;
            root._setBright = -1;
        }
    }
}
