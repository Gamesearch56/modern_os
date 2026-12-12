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
    // Along the row the round ends need a little more room than above
    // and below the icons, so the first and last icon sit evenly inside.
    readonly property real _ends: DockLayout.backMargin + Tokens.spacing.sm
    readonly property real _len: Math.min(root._laneLen, Dock.rowLength + root._ends * 2)
    readonly property real _crossFull: root.vertical ? (parent ? parent.width : 0) : (parent ? parent.height : 0)
    readonly property real _cross: Math.min(root._crossFull, DockLayout.backCross)
    // A pill: fully round ends.
    readonly property real _radius: Math.min(root.width, root.height) / 2

    visible: DockLayout.background && root._len > 0
    width: root.vertical ? root._cross : root._len
    height: root.vertical ? root._len : root._cross
    x: ((parent ? parent.width : 0) - width) / 2
    y: root.vertical ? (root.lane ? root.lane.y : 0) + (root._laneLen - height) / 2
        : ((parent ? parent.height : 0) - height) / 2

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
