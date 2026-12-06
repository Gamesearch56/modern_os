pragma Singleton

import Quickshell
import QtQuick
import "../Commons"

// The Mediaplayer's edit mode: marks drawn on the video, each shown for a
// few seconds from where it was drawn, undo and redo, and saving them.
// Marks are in frame units (the longer side is 1000), so they stay put
// when the window changes size. player-io's annotate burns them into a
// copy beside the video (also put on the clipboard as a file) or into the
// video itself. Nothing is written until a save.
Singleton {
    id: root

    readonly property var tools: ["pen", "highlight", "rect", "ellipse", "arrow", "text", "pixelate"]
    readonly property var levels: [2, 4, 8]
    readonly property var durations: [2, 4, 8]
    readonly property real units: 1000
    // Containers an overwrite can write back (scripts/lib/player_edit.py).
    readonly property var _writable: ["mp4", "m4v", "mov", "mkv"]

    property bool active: false
    property string tool: "pen"
    property int colorIndex: 0
    property int level: 1
    property int duration: 1
    property var marks: []
    property var _undo: []
    property var _redo: []
    property bool saving: false

    readonly property color color: Colors.markers[root.colorIndex] ?? Colors.color.error
    readonly property real seconds: root.durations[root.duration] ?? 4
    readonly property bool dirty: root.marks.length > 0
    readonly property bool canUndo: root._undo.length > 0
    readonly property bool canRedo: root._redo.length > 0
    readonly property real strokeWidth: root.units / 1000 * root.levels[root.level]
    readonly property real textSize: Math.max(12, root.strokeWidth * 6)
    readonly property bool canOverwrite: root._writable.indexOf(String(PlayerDoc.name).split(".").pop().toLowerCase()) >= 0

    signal saved(string path, string mode)

    function start() {
        root._reset();
        root.tool = "pen";
        root.active = true;
    }

    function stop() {
        root.active = false;
        root._reset();
    }

    function _reset() {
        root.marks = [];
        root._undo = [];
        root._redo = [];
    }

    // The marks showing at `ms` into the video.
    function at(ms: real): var {
        const s = ms / 1000;
        return root.marks.filter(m => m.from <= s && s < m.to);
    }

    // mark from the drawing layer, shown from `ms` for the chosen seconds.
    function add(mark: var, ms: real) {
        const from = Math.max(0, Math.round(ms) / 1000);
        root._undo = root._undo.concat([root.marks]);
        root._redo = [];
        root.marks = root.marks.concat([Object.assign({}, mark, { from: from, to: from + root.seconds })]);
    }

    function undo() {
        if (!root.canUndo)
            return;
        root._redo = root._redo.concat([root.marks]);
        root.marks = root._undo[root._undo.length - 1];
        root._undo = root._undo.slice(0, -1);
    }

    function redo() {
        if (!root.canRedo)
            return;
        root._undo = root._undo.concat([root.marks]);
        root.marks = root._redo[root._redo.length - 1];
        root._redo = root._redo.slice(0, -1);
    }

    function _copyName(): string {
        const name = PlayerDoc.name;
        const dot = name.lastIndexOf(".");
        return I18n.t("player.edit.copyName", { name: dot > 0 ? name.slice(0, dot) : name }) + ".mp4";
    }

    // mode "copy": a new MP4 beside the video. mode "overwrite": the video
    // itself. `box` is the frame in mark units, `turn` the view's turn.
    function save(mode: string, box: var, turn: int) {
        if (root.saving || !PlayerDoc.path.length || !root.dirty)
            return;
        const spec = { rotate: turn, box: box, font: Typography.family.ui, marks: root.marks };
        const args = ["annotate", PlayerDoc.path, "--mode", mode];
        if (mode === "copy")
            args.push("--name", root._copyName());
        else if (PlayerDoc.info.mtime)
            args.push("--expect", String(PlayerDoc.info.mtime));
        root.saving = true;
        PlayerIo.runInput(args, JSON.stringify(spec), (out) => {
            root.saving = false;
            if (!out.ok) {
                PlayerDoc.say(out.error);
                return;
            }
            root.stop();
            root.saved(out.path, mode);
        });
    }
}
