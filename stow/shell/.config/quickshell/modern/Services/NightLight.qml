// Night light: warmer screen colours through hyprsunset, switched by
// hand or on a daily schedule. Settings → Displays; quick tile in the
// notification centre; `qs -c modern ipc call nightlight toggle`.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"
import "nightLight.js" as Sched

Singleton {
    id: root

    readonly property var _cfg: Config.nightLight
    readonly property bool scheduled: String(root._cfg.schedule || "manual") === "schedule"
    readonly property string from: String(root._cfg.from || "21:00")
    readonly property string to: String(root._cfg.to || "07:00")
    readonly property int temperature: Math.max(2500, Math.min(6500, Number(root._cfg.temperature) || 4000))

    // hyprsunset is installed (checked at start and after installing it).
    property bool available: false
    readonly property bool installing: install.running

    property bool _inWindow: false
    // A tap on the tile while scheduled wins until the schedule flips.
    property var _override: null

    readonly property bool active: root.scheduled
        ? (root._override !== null ? root._override : root._inWindow)
        : !!root._cfg.enabled

    on_InWindowChanged: root._override = null
    onScheduledChanged: root._override = null

    function toggle() {
        if (root.scheduled)
            root._override = !root.active;
        else
            ConfigWrite.set("nightLight.enabled", !root.active);
    }

    function installHyprsunset() {
        if (!install.running)
            install.running = true;
    }

    function _tick() {
        const d = new Date();
        root._inWindow = Sched.inWindow(d.getHours() * 60 + d.getMinutes(),
            Sched.minutes(root.from), Sched.minutes(root.to));
    }

    onFromChanged: root._tick()
    onToChanged: root._tick()

    Timer {
        interval: Motion.scheduleTickMs
        running: root.scheduled
        repeat: true
        triggeredOnStart: true
        onTriggered: root._tick()
    }

    // scripts/night-light.sh steers one background hyprsunset (log:
    // ~/.local/state/modern/nightlight.log). Changes in a row are sent once.
    onActiveChanged: apply.restart()
    onTemperatureChanged: apply.restart()
    onAvailableChanged: apply.restart()

    Timer {
        id: apply
        interval: Motion.shortMs
        onTriggered: {
            if (!root.available)
                return;
            if (run.running) {
                apply.restart();
                return;
            }
            run.command = root.active
                ? [Paths.script("night-light.sh"), "on", String(root.temperature)]
                : [Paths.script("night-light.sh"), "off"];
            run.running = true;
        }
    }

    Process {
        id: run
        onExited: code => {
            if (code !== 0)
                Logger.warn("NightLight", "night-light.sh failed: " + code);
        }
    }

    Process {
        id: probe
        command: ["sh", "-c", "command -v hyprsunset"]
        running: true
        onExited: code => root.available = code === 0
    }

    Process {
        id: install
        command: [Paths.script("pkg-mutate.sh"), "install", "hyprsunset"]
        onExited: () => probe.running = true
    }

    IpcHandler {
        target: "nightlight"
        function toggle(): void {
            root.toggle();
        }
    }
}
