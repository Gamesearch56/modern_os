// Privacy indicators: who is using the microphone, a camera or the
// screen right now. PipeWire streams for the microphone and screen
// sharing (Audio already tracks every node), plus a look at open
// /dev/video* for apps that read a camera directly. The bar shows a dot
// while anything is in use (Modules/Bar/widgets/privacy). Off with
// privacyIndicators.enabled (Settings → Privacy).
pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import QtQuick
import "../Commons"
import "privacyStreams.js" as Streams

Singleton {
    id: root

    readonly property bool enabled: Config.privacyIndicators.enabled !== false
    property var directCamera: []

    readonly property var _scan: {
        void Pipewire.nodes.values;
        const vals = Pipewire.nodes.values || [];
        const out = [];
        for (let i = 0; i < vals.length; i++) {
            const n = vals[i];
            if (!n)
                continue;
            void n.ready;
            void n.properties;
            const p = n.properties || {};
            const corked = String(p["pulse.corked"] || "").toLowerCase();
            out.push({ props: p, corked: corked === "true" || corked === "1" });
        }
        return Streams.scan(out);
    }

    readonly property var micApps: root.enabled ? root._scan.mic : []
    readonly property var cameraApps: {
        if (!root.enabled)
            return [];
        const list = root._scan.camera.slice();
        for (const n of root.directCamera) {
            if (list.indexOf(n) < 0)
                list.push(n);
        }
        return list;
    }
    readonly property var screenApps: root.enabled ? root._scan.screen : []
    readonly property bool mic: root.micApps.length > 0
    readonly property bool camera: root.cameraApps.length > 0
    readonly property bool screen: root.enabled && (root._scan.sharing || root.screenApps.length > 0)
    readonly property bool active: root.mic || root.camera || root.screen

    // Every node, so the properties above are filled in.
    PwObjectTracker {
        objects: root.enabled ? (Pipewire.nodes.values || []) : []
    }

    Process {
        id: cam
        command: [Paths.script("privacy-camera.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text || "[]");
                    root.directCamera = Array.isArray(d) ? d : [];
                } catch (e) {
                    root.directCamera = [];
                }
            }
        }
    }

    Timer {
        interval: Motion.durationWifiScan / 2
        running: root.enabled
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!cam.running)
                cam.running = true;
        }
    }
}
