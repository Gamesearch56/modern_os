// "Hintergrund anzeigen" (dock.background): a glass panel behind the
// icons, as long as the row (pins, trash, all-apps button) plus the
// padding, never longer than the strip.
import QtQuick
import "../../Commons"
import "../../Services"

Item {
    id: root

    property bool vertical: false
    // The scrolling row's area inside the strip.
    property Item lane: null

    readonly property real _laneLen: root.lane ? (root.vertical ? root.lane.height : root.lane.width) : 0
    readonly property real _len: Math.min(root._laneLen, Dock.rowLength + DockLayout.pad * 2)

    visible: DockLayout.background && root._len > 0
    width: root.vertical ? (parent ? parent.width : 0) : root._len
    height: root.vertical ? root._len : (parent ? parent.height : 0)
    x: root.vertical ? 0 : ((parent ? parent.width : 0) - width) / 2
    y: root.vertical ? (root.lane ? root.lane.y : 0) + (root._laneLen - height) / 2 : 0

    Rectangle {
        anchors.fill: parent
        radius: Math.min(Tokens.radius.xl, Math.min(parent.width, parent.height) / 2)
        color: Colors.color.surface
        opacity: Chrome.washOpacity
    }

    Rectangle {
        anchors.fill: parent
        radius: Math.min(Tokens.radius.xl, Math.min(parent.width, parent.height) / 2)
        color: "transparent"
        border.color: Colors.color.outlineVariant
        border.width: Tokens.stroke.hairline
    }
}
