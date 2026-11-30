pragma Singleton

import Quickshell
import QtQuick
import "../Commons"

// Texteditor view preferences in config.json → editor. A change shows at
// once in this window and is written after a short pause, so a run of
// Ctrl+scroll zoom steps is one write instead of one per notch.
Singleton {
    id: root

    readonly property int zoomMin: 50
    readonly property int zoomMax: 300
    readonly property int zoomStep: 10

    property bool wordWrap: Config.editor.wordWrap !== false
    property bool statusBar: Config.editor.statusBar !== false
    property bool monospace: Config.editor.monospace !== false
    property bool lineNumbers: Config.editor.lineNumbers !== false
    readonly property var recent: {
        void Config.generation;
        const list = Config.editor.recent;
        const out = [];
        const n = list && list.length ? list.length : 0;
        for (let i = 0; i < n; i++) {
            const path = String(list[i] || "");
            if (path.charAt(0) === "/")
                out.push(path);
        }
        return out;
    }
    property int zoom: root._clamp(Config.editor.zoom ?? 100)

    property var _pending: ({})

    function _clamp(value: real): int {
        const v = Math.round(Number(value) || 100);
        return Math.max(root.zoomMin, Math.min(root.zoomMax, v));
    }

    function _keep(name: string, value: var) {
        const next = Object.assign({}, root._pending);
        next[name] = value;
        root._pending = next;
        writeSoon.restart();
    }

    function setWordWrap(on: bool) {
        root.wordWrap = on;
        root._keep("wordWrap", on);
    }

    function setStatusBar(on: bool) {
        root.statusBar = on;
        root._keep("statusBar", on);
    }

    function setMonospace(on: bool) {
        root.monospace = on;
        root._keep("monospace", on);
    }

    function setLineNumbers(on: bool) {
        root.lineNumbers = on;
        root._keep("lineNumbers", on);
    }

    // The File menu shows the last few files. Newest first, no duplicates.
    function remember(path: string) {
        const nextPath = String(path || "");
        if (nextPath.charAt(0) !== "/")
            return;
        const next = [nextPath];
        const cur = root._pending.recent || root.recent || [];
        for (let i = 0; i < cur.length && next.length < 8; i++) {
            if (cur[i] !== nextPath)
                next.push(cur[i]);
        }
        root._keep("recent", next);
    }

    function setZoom(value: real) {
        const v = root._clamp(value);
        if (v === root.zoom)
            return;
        root.zoom = v;
        root._keep("zoom", v);
    }

    function zoomBy(steps: int) {
        root.setZoom(root.zoom + steps * root.zoomStep);
    }

    function flush() {
        writeSoon.stop();
        const pending = root._pending;
        root._pending = ({});
        for (const name in pending)
            ConfigWrite.set("editor." + name, pending[name]);
    }

    Timer {
        id: writeSoon
        interval: Motion.configWriteMs
        onTriggered: root.flush()
    }
}
