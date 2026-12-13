// "Hintergrund anzeigen" (dock.background): a rounded glass panel that
// hugs the icons (pins, trash, all-apps button) with a small margin.
// The dock's own padding ("Abstand oben und unten") stays outside it.
import QtQuick
import "../../Commons"
import "../../Services"

Item {
    id: root

    property bool vertical: false
    // The scrolling row's area inside the strip.
    property Item lane: null

    readonly property real _laneLen: root.lane ? (root.vertical ? root.lane.height : root.lane.width) : 0
    // Along the row the round ends need more room than above and below:
    // an app icon at an end gets more, the smaller trash (start, while
    // dragging) and all-apps button (end) less, so both ends look even.
    readonly property real _appEnd: DockLayout.backMargin + Tokens.spacing.lg
    readonly property real _toolEnd: DockLayout.backMargin + Tokens.spacing.xs
    readonly property real _start: Dock.trashShown ? root._toolEnd : root._appEnd
    readonly property real _end: DockLayout.allApps ? root._toolEnd : root._appEnd
    readonly property real _len: Math.min(root._laneLen, Dock.rowLength + root._start + root._end)
    // Where the row starts in the lane (it is centred there while it fits).
    readonly property real _rowAt: Math.max(0, (root._laneLen - Dock.rowLength) / 2)
    readonly property real _along: (root.lane ? (root.vertical ? root.lane.y : root.lane.x) : 0)
        + Math.max(0, Math.min(root._laneLen - root._len, root._rowAt - root._start))
    readonly property real _crossFull: root.vertical ? (parent ? parent.width : 0) : (parent ? parent.height : 0)
    readonly property real _cross: Math.min(root._crossFull, DockLayout.backCross)
    // A pill: fully round ends.
    readonly property real _radius: Math.min(root.width, root.height) / 2

    visible: DockLayout.background && root._len > 0
    width: root.vertical ? root._cross : root._len
    height: root.vertical ? root._len : root._cross
    x: root.vertical ? ((parent ? parent.width : 0) - width) / 2 : root._along
    y: root.vertical ? root._along : ((parent ? parent.height : 0) - height) / 2

    Rectangle {
        anchors.fill: parent
        radius: root._radius
        color: Colors.color.surface
        opacity: Chrome.washOpacity
    }

    Rectangle {
        anchors.fill: parent
        radius: root._radius
        color: "transparent"
        border.color: Colors.color.outlineVariant
        border.width: Tokens.stroke.hairline
    }
}
