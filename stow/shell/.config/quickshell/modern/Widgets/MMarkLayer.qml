import QtQuick
import "../Commons"
import "markops.js" as Ops

// Drawing marks over a picture or a video frame. `area` is where the
// picture sits on screen, `factor` screen pixels per picture unit, and
// boxW x boxH the picture in its own units. A press starts a mark
// (`started`), a drag shapes it, the release reports it (`added`, or
// `cropped` for the crop tool). Text is typed where the picture was
// clicked, in a frame whose edge drags it elsewhere first; Enter or a click
// elsewhere keeps it. `marks` are the ones to
// show; pixelated areas sample `source` (the picture's item, where the
// picture sits at `sourceArea`), so the preview stacks the way the saved
// file does. A zoomed picture only changes `area` and `factor`; the marks
// stay in picture units. The wheel and middle button pass through, so the
// view underneath can zoom and pan. With no tool ("") clicks pass through
// too; a click beside the picture keeps typed text and reports `outside`
// (the bar then drops the tool).
Item {
    id: root

    property string tool: "pen"
    property color color: Colors.color.error
    property real strokeWidth: 2
    property real textSize: 12
    property rect area: Qt.rect(0, 0, 0, 0)
    property real factor: 1
    property real boxW: 0
    property real boxH: 0
    property Item source: null
    property rect sourceArea: root.area
    property var marks: []
    property var crop: null

    readonly property bool typingNow: root._typing
    property bool _typing: false
    readonly property bool _boxTool: ["rect", "ellipse", "pixelate", "crop"].indexOf(root.tool) >= 0
    property var _draft: null
    property point _from

    signal started()
    signal outside()
    signal added(var mark)
    signal cropped(var rect)

    function _toBox(x: real, y: real): point {
        const f = root.factor > 0 ? root.factor : 1;
        return Qt.point(Ops.clamp((x - root.area.x) / f, 0, root.boxW), Ops.clamp((y - root.area.y) / f, 0, root.boxH));
    }

    function _toScreen(b: var): rect {
        return Qt.rect(root.area.x + b.x * root.factor, root.area.y + b.y * root.factor, b.w * root.factor, b.h * root.factor);
    }

    function _inSource(b: var): rect {
        const f = root.boxW > 0 ? root.sourceArea.width / root.boxW : 1;
        return Qt.rect(root.sourceArea.x + b.x * f, root.sourceArea.y + b.y * f, b.w * f, b.h * f);
    }

    function _ink(alpha: real): var {
        return { color: String(root.color), alpha: alpha };
    }

    function _start(p: point) {
        root._from = p;
        if (root.tool === "pen" || root.tool === "highlight") {
            const hi = root.tool === "highlight";
            root._draft = Object.assign({ kind: "path", points: [[Ops.round1(p.x), Ops.round1(p.y)]],
                width: Ops.round1(root.strokeWidth * (hi ? Ops.highlightScale : 1)) }, root._ink(hi ? Ops.highlightAlpha : 1));
        } else {
            root._move(p);
        }
    }

    function _move(p: point) {
        const d = root._draft;
        if (d && d.kind === "path") {
            const last = d.points[d.points.length - 1];
            if (Math.hypot(p.x - last[0], p.y - last[1]) * root.factor < Ops.minStep)
                return;
            root._draft = Object.assign({}, d, { points: d.points.concat([[Ops.round1(p.x), Ops.round1(p.y)]]) });
        } else if (root.tool === "arrow") {
            root._draft = Object.assign({ kind: "arrow", width: Ops.round1(root.strokeWidth) },
                Ops.arrow(root._from.x, root._from.y, p.x, p.y, root.strokeWidth), root._ink(1));
        } else if (root._boxTool) {
            const b = Ops.roundBox(Ops.box(root._from, p));
            const block = Math.max(2, Math.round(Math.max(root.boxW, root.boxH) / 1000 * Ops.pixelBlocks));
            root._draft = root.tool === "pixelate" ? Object.assign({ kind: "pixelate", block: block }, b)
                : root.tool === "crop" ? Object.assign({ kind: "crop" }, b)
                : Object.assign({ kind: root.tool, width: Ops.round1(root.strokeWidth) }, b, root._ink(1));
        }
    }

    function _end() {
        const d = root._draft;
        root._draft = null;
        if (!d)
            return;
        const tiny = d.kind === "arrow"
            ? Math.hypot(d.head[0][0] - d.points[0][0], d.head[0][1] - d.points[0][1]) * root.factor < 6
            : d.w !== undefined && (d.w * root.factor < 3 || d.h * root.factor < 3);
        if (tiny)
            return;
        if (d.kind === "crop")
            root.cropped({ x: d.x, y: d.y, w: d.w, h: d.h });
        else
            root.added(d);
    }

    function cancelText() {
        typing.text = "";
        root._typing = false;
    }

    function commitText() {
        if (!root._typing)
            return;
        const text = typing.text.trim();
        if (text.length)
            root.added(Object.assign({ kind: "text", x: Ops.round1(typing.at.x), y: Ops.round1(typing.at.y), text: text,
                size: Ops.round1(root.textSize) }, root._ink(1)));
        root.cancelText();
    }

    Repeater {
        model: Ops.layers(root.marks)
        delegate: Item {
            required property var modelData
            anchors.fill: parent

            ShaderEffectSource {
                readonly property var box: modelData.pixelate ? root._toScreen(modelData.pixelate) : Qt.rect(0, 0, 0, 0)
                visible: !!modelData.pixelate && !!root.source
                sourceItem: visible ? root.source : null
                x: box.x
                y: box.y
                width: box.width
                height: box.height
                sourceRect: modelData.pixelate ? root._inSource(modelData.pixelate) : Qt.rect(0, 0, 0, 0)
                smooth: false
                textureSize: modelData.pixelate ? Qt.size(Math.max(1, Math.round(modelData.pixelate.w / modelData.pixelate.block)),
                    Math.max(1, Math.round(modelData.pixelate.h / modelData.pixelate.block))) : Qt.size(1, 1)
            }

            MMarkCanvas {
                anchors.fill: parent
                marks: modelData.marks
                area: root.area
                factor: root.factor
            }
        }
    }

    MMarkCanvas {
        anchors.fill: parent
        marks: root._draft && root._draft.kind !== "crop" && root._draft.kind !== "pixelate" ? [root._draft] : []
        area: root.area
        factor: root.factor
    }

    MMarkCrop {
        anchors.fill: parent
        area: root.area
        crop: root._draft && (root._draft.kind === "crop" || root._draft.kind === "pixelate") ? root._toScreen(root._draft)
            : root.crop ? root._toScreen(root.crop) : Qt.rect(0, 0, 0, 0)
        dim: !(root._draft && root._draft.kind === "pixelate")
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.tool.length > 0 || root.typingNow
        cursorShape: root.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
        preventStealing: true
        onPressed: (mouse) => {
            // The text frame's own edge drags it; that press is not a click elsewhere.
            if (root._typing && typingBox.contains(typingBox.mapFromItem(root, mouse.x, mouse.y))) {
                mouse.accepted = false;
                return;
            }
            root.commitText();
            const a = root.area;
            if (mouse.x < a.x || mouse.y < a.y || mouse.x > a.x + a.width || mouse.y > a.y + a.height) {
                root.outside();
                return;
            }
            if (!root.tool.length)
                return;
            root.started();
            const p = root._toBox(mouse.x, mouse.y);
            if (root.tool === "text") {
                typing.at = p;
                root._typing = true;
                typing.forceActiveFocus();
                return;
            }
            root._start(p);
        }
        onPositionChanged: (mouse) => { if (pressed && root._draft !== null) root._move(root._toBox(mouse.x, mouse.y)); }
        onReleased: root._end()
    }

    // The text being typed, in a frame: its edge moves the text (picture
    // units, kept on the picture), the inside places the cursor as usual.
    Item {
        id: typingBox
        readonly property real pad: Tokens.spacing.sm
        visible: root._typing
        x: root.area.x + typing.at.x * root.factor - pad
        y: root.area.y + typing.at.y * root.factor - pad
        width: typing.width + pad * 2
        height: typing.height + pad * 2

        Rectangle {
            anchors.fill: parent
            color: "transparent"
            radius: Tokens.radius.small
            border.color: Colors.color.primary
            border.width: Tokens.stroke.focus
        }

        HoverHandler {
            cursorShape: Qt.SizeAllCursor
        }

        DragHandler {
            property point start
            target: null
            onActiveChanged: if (active) start = typing.at
            onActiveTranslationChanged: {
                if (!active)
                    return;
                const f = root.factor > 0 ? root.factor : 1;
                typing.at = Qt.point(Ops.clamp(start.x + activeTranslation.x / f, 0, root.boxW),
                    Ops.clamp(start.y + activeTranslation.y / f, 0, root.boxH));
            }
        }

        TextInput {
            id: typing
            property point at
            x: typingBox.pad
            y: typingBox.pad
            width: Math.max(implicitWidth, Tokens.spacing.xxl * 2)
            color: root.color
            font.family: Typography.family.ui
            font.pixelSize: Math.max(1, root.textSize * root.factor)
            selectByMouse: true
            Keys.onReturnPressed: root.commitText()
            Keys.onEnterPressed: root.commitText()

            HoverHandler {
                cursorShape: Qt.IBeamCursor
            }
        }
    }
}
