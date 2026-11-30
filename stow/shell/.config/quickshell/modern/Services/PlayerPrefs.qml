pragma Singleton

import Quickshell
import QtQuick
import "../Commons"

// Mediaplayer preferences in config.json → player. Volume and repeat
// follow the last window and are written after a short pause, like
// ViewerPrefs. The mute switch is only whether a new window starts
// muted; it is written at once. An open window keeps its own sound.
// The file arrives after the first paint, and a nested bool may not
// signal, so the saved mute is read again once the file has loaded.
// The seek steps are only read.
Singleton {
    id: root

    readonly property real volumeStep: 0.05

    property real volume: root._clamp(Config.player.volume, 0, 1, 1)
    property bool muted: true
    property bool loop: Config.player.loop !== false
    property bool info: Config.player.info === true
    readonly property int seekSeconds: Math.round(root._clamp(Config.player.seekSeconds, 1, 60, 5))
    readonly property int jumpSeconds: Math.round(root._clamp(Config.player.jumpSeconds, 5, 600, 60))

    // A choice in this window wins over a reload of the file it just wrote.
    property bool _chosen: false
    property var _pending: ({})

    function _clamp(value: var, low: real, high: real, fallback: real): real {
        const n = Number(value);
        return isFinite(n) ? Math.max(low, Math.min(high, n)) : fallback;
    }

    function _keep(name: string, value: var) {
        const next = Object.assign({}, root._pending);
        next[name] = value;
        root._pending = next;
        writeSoon.restart();
    }

    // Until the user moves the switch, follow the file. The fallback is
    // muted, which would hide a saved "off" if the load never landed.
    function _adopt() {
        if (root._chosen || !Config.loaded)
            return;
        root.muted = Config.player.muted !== false;
    }

    function rememberVolume(value: real) {
        const next = Math.round(root._clamp(value, 0, 1, root.volume) * 100) / 100;
        root.volume = next;
        root._keep("volume", root.volume);
    }

    function setVolume(value: real) {
        root.rememberVolume(value);
    }

    function nudgeVolume(steps: int) {
        root.setVolume(root.volume + steps * root.volumeStep);
    }

    function setMuted(on: bool) {
        root._chosen = true;
        root.muted = on;
        root._keep("muted", on);
        root.flush();
    }

    function setLoop(on: bool) {
        root.loop = on;
        root._keep("loop", on);
    }

    function setInfo(on: bool) {
        root.info = on;
        root._keep("info", on);
    }

    function flush() {
        writeSoon.stop();
        const pending = root._pending;
        root._pending = ({});
        let wrote = false;
        for (const name in pending) {
            ConfigWrite.set("player." + name, pending[name]);
            wrote = true;
        }
        if (wrote)
            ConfigWrite.flush();
    }

    Component.onCompleted: root._adopt()

    Connections {
        target: Config
        function onLoadedChanged() { root._adopt(); }
        function onGenerationChanged() { root._adopt(); }
    }

    Timer {
        id: writeSoon
        interval: Motion.configWriteMs
        onTriggered: root.flush()
    }
}
