// Privacy indicators: who is using the microphone, a camera or the
// screen right now. PipeWire streams for the microphone and screen
// sharing (Audio already tracks every node), plus a look at open
// /dev/video* for apps that read a camera directly. The bar shows a dot
// while anything is in use (Modules/Bar/widgets/privacy). Off with
// privacyIndicators.enabled (Settings → Privacy). reveal() brings up the
// window of the app behind a stream (a click in the panel).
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
    // name → process ids, for the camera check's programs.
    property var _cameraPids: ({})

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

    // The processes behind an app name in the panel.
    function pidsOf(name: string): var {
        const a = (root._scan.pids || {})[name] || [];
        const b = root._cameraPids[name] || [];
        return a.concat(b.filter(p => a.indexOf(p) < 0));
    }

    // Brings up the window of the app behind `name` (on its workspace; a
    // hidden background app comes to the current one). Its stream often
    // runs in a helper under the app's main process, so the owner is
    // looked up along each process' parents (privacy-owner.sh).
    function reveal(name: string): bool {
        const pids = root.pidsOf(name);
        if (!pids.length)
            return false;
        owner.command = [Paths.script("privacy-owner.sh")].concat(pids.map(String));
        owner.running = true;
        return true;
    }

    Process {
        id: owner
        stdout: StdioCollector {
            onStreamFinished: {
                let chains = [];
                try {
                    chains = JSON.parse(this.text || "[]");
                } catch (e) {
                    chains = [];
                }
                const entry = Streams.ownerOf(chains, Taskbar.entries || []);
                if (entry)
                    Taskbar.activate(entry);
                else
                    Logger.info("Privacy", "no window for processes " + JSON.stringify(chains));
            }
        }
    }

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
                    const list = Array.isArray(d) ? d : [];
                    const pids = {};
                    root.directCamera = list.map(x => {
                        const name = String(typeof x === "string" ? x : (x && x.name) || "");
                        if (x && Array.isArray(x.pids))
                            pids[name] = x.pids;
                        return name;
                    }).filter(n => n.length);
                    root._cameraPids = pids;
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
