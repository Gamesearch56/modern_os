import QtQuick
import "../../Commons"
import "../../Services"
import "textops.js" as TextOps

// Line numbers beside the page. They scroll with the text. Wrapped
// lines keep a number only on their first row. The current line is
// drawn stronger so a long note stays easy to follow.
Item {
    id: root

    property var edit: null
    property var flick: null
    property var metrics: null

    signal jump(int line)

    readonly property bool shown: EditorPrefs.lineNumbers && !!root.edit && !!root.flick
    visible: root.shown
    implicitWidth: root.shown
        ? root._digits * (root.metrics ? root.metrics.advanceWidth("8") : 0) + Tokens.spacing.sm * 2
        : 0
    width: implicitWidth
    clip: true

    property int _digits: 2
    property int _current: 1
    property var _rows: []

    function refresh() {
        if (!root.shown || !root.metrics)
            return;
        const text = String(root.edit.text || "");
        const total = TextOps.lineCount(text);
        root._digits = Math.max(2, String(total).length);
        root._current = TextOps.lineCol(text, root.edit.cursorPosition).line;
        const top = root.flick.contentY;
        const bottom = top + root.flick.height;
        const rows = [];
        let at = 0;
        for (let line = 1; line <= total; line++) {
            const rect = root.edit.positionToRectangle(at);
            const h = Math.max(rect.height, root.metrics.lineSpacing);
            if (rect.y + h >= top && rect.y <= bottom)
                rows.push({ line: line, y: rect.y - top, h: h });
            if (rect.y > bottom)
                break;
            const nl = text.indexOf("\n", at);
            if (nl < 0)
                break;
            at = nl + 1;
        }
        root._rows = rows;
    }

    function _lineAt(y: real): int {
        const text = String(root.edit.text || "");
        const total = TextOps.lineCount(text);
        const atY = y + root.flick.contentY;
        let at = 0;
        let hit = 1;
        for (let line = 1; line <= total; line++) {
            const rect = root.edit.positionToRectangle(at);
            const h = Math.max(rect.height, root.metrics.lineSpacing);
            hit = line;
            if (atY < rect.y + h)
                break;
            const nl = text.indexOf("\n", at);
            if (nl < 0)
                break;
            at = nl + 1;
        }
        return hit;
    }

    function schedule() {
        if (root.shown)
            settle.restart();
    }

    Timer {
        id: settle
        interval: Motion.shortMs
        onTriggered: root.refresh()
    }

    Connections {
        target: root.edit
        function onTextChanged() { root.schedule(); }
        function onCursorPositionChanged() { root.schedule(); }
    }

    Connections {
        target: root.flick
        function onContentYChanged() { root.schedule(); }
        function onHeightChanged() { root.schedule(); }
    }

    onShownChanged: root.schedule()
    Component.onCompleted: root.schedule()

    Repeater {
        model: root._rows
        delegate: Text {
            required property var modelData
            y: modelData.y
            width: root.width - Tokens.spacing.sm
            height: modelData.h
            text: String(modelData.line)
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            font: root.edit.font
            color: modelData.line === root._current ? Colors.color.primary : Colors.color.onSurfaceVariant
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.shown
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => root.jump(root._lineAt(mouse.y))
    }
}
