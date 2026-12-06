pragma Singleton

import Quickshell
import QtQuick
import "../Commons"

// The Imageviewer's edit mode: the marks drawn on the picture, the crop,
// undo and redo, and saving them. Marks are in pixels of the picture as
// shown (after the view's turn); viewer-io's annotate draws them into a
// copy next to the picture, which also goes to the clipboard, or over the
// picture itself. Nothing is written until a save.
Singleton {
    id: root

    readonly property var tools: ["pen", "highlight", "rect", "ellipse", "arrow", "text", "pixelate", "crop"]
    readonly property var levels: [2, 4, 8]

    property bool active: false
    property string tool: "pen"
    property int colorIndex: 0
    property int level: 1
    property var marks: []
    property var crop: null
    property var _undo: []
    property var _redo: []
    property bool saving: false

    readonly property color color: Colors.markers[root.colorIndex] ?? Colors.color.error
    readonly property bool dirty: root.marks.length > 0 || !!root.crop
    readonly property bool canUndo: root._undo.length > 0
    readonly property bool canRedo: root._redo.length > 0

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
        root.crop = null;
        root._undo = [];
        root._redo = [];
    }

    // Stroke width in picture pixels: the same look on a phone photo and
    // on a 4K screenshot, at three thicknesses.
    function strokeWidth(boxW: real, boxH: real): real {
        const unit = Math.max(boxW, boxH) / 1000;
        return Math.max(2, unit * root.levels[root.level]);
    }

    function textSize(boxW: real, boxH: real): real {
        return Math.max(12, root.strokeWidth(boxW, boxH) * 6);
    }

    function _remember() {
        root._undo = root._undo.concat([{ marks: root.marks, crop: root.crop }]);
        root._redo = [];
    }

    function add(mark: var) {
        root._remember();
        root.marks = root.marks.concat([mark]);
    }

    function setCrop(rect: var) {
        root._remember();
        root.crop = rect;
    }

    function undo() {
        if (!root.canUndo)
            return;
        const last = root._undo[root._undo.length - 1];
        root._redo = root._redo.concat([{ marks: root.marks, crop: root.crop }]);
        root._undo = root._undo.slice(0, -1);
        root.marks = last.marks;
        root.crop = last.crop;
    }

    function redo() {
        if (!root.canRedo)
            return;
        const next = root._redo[root._redo.length - 1];
        root._undo = root._undo.concat([{ marks: root.marks, crop: root.crop }]);
        root._redo = root._redo.slice(0, -1);
        root.marks = next.marks;
        root.crop = next.crop;
    }

    function _copyName(): string {
        const name = ViewerDoc.name;
        const dot = name.lastIndexOf(".");
        const stem = dot > 0 ? name.slice(0, dot) : name;
        return I18n.t("viewer.edit.copyName", { name: stem }) + (dot > 0 ? name.slice(dot) : "");
    }

    // mode "copy": a new file beside the picture, shown next and copied to
    // the clipboard. mode "overwrite": the picture itself.
    function save(mode: string) {
        if (root.saving || !ViewerDoc.path.length)
            return;
        const spec = {
            rotate: ViewerDoc.rotation,
            crop: root.crop,
            font: Typography.family.ui,
            marks: root.marks
        };
        const args = ["annotate", ViewerDoc.path, "--mode", mode];
        if (mode === "copy")
            args.push("--name", root._copyName());
        else if (ViewerDoc.info.mtime)
            args.push("--expect", String(ViewerDoc.info.mtime));
        root.saving = true;
        ViewerIo.runInput(args, JSON.stringify(spec), (out) => {
            root.saving = false;
            if (!out.ok) {
                ViewerDoc.say(out.error);
                return;
            }
            root.stop();
            if (mode === "copy")
                ViewerDoc.open([out.path]);
            else
                ViewerDoc.reloadSaved(out);
        });
    }
}
