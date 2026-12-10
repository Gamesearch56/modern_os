import QtQuick
import "../../Commons"
import "../../Services"

// A soft, pulsing outline around the bar or the dock, so "up here" and
// "down there" in the card point at something. The bar gets its whole
// strip; the dock a frame just around its icons.
Item {
    id: root

    property string mark: ""

    readonly property bool _bar: root.mark === "bar"
    readonly property string _edge: root._bar ? BarLayout.position
        : root.mark === "dock" ? DockLayout.position : ""
    readonly property bool _side: root._edge === "left" || root._edge === "right"
    readonly property real _pad: Tokens.spacing.sm
    // Across the edge: the bar strip, or the dock strip (which sits on the
    // screen edge) plus a margin on the inner side.
    readonly property real _depth: root._bar ? BarLayout.strip : DockLayout.cross + root._pad - Tokens.spacing.xxs
    readonly property real _gap: root._bar ? 0 : Tokens.spacing.xxs
    // Along the edge: the whole bar, or the dock's row of icons.
    readonly property real _length: {
        const full = root._side ? root.height : root.width;
        if (root._bar)
            return full;
        const n = Math.max(1, Dock.apps().length);
        const row = Dock.rowLength > 0 ? Dock.rowLength
            : n * DockLayout.iconSize + (n - 1) * DockLayout.gap;
        return Math.min(row + DockLayout.pad * 2 + root._pad * 2, full);
    }

    Rectangle {
        id: band
        visible: root._edge.length > 0
        width: root._side ? root._depth : root._length
        height: root._side ? root._length : root._depth
        x: root._edge === "left" ? root._gap
            : root._edge === "right" ? root.width - root._gap - root._depth
            : (root.width - width) / 2
        y: root._edge === "top" ? root._gap
            : root._edge === "bottom" ? root.height - root._gap - root._depth
            : (root.height - height) / 2
        color: "transparent"
        radius: Tokens.radius.large
        border.width: Tokens.stroke.focus * 2
        border.color: Colors.color.primary

        SequentialAnimation on opacity {
            running: band.visible && Motion.scale !== 0
            loops: Animation.Infinite
            NumberAnimation { from: 1; to: Tokens.dimmedOpacity; duration: Motion.extraLongMs * 2; easing.type: Easing.InOutSine }
            NumberAnimation { from: Tokens.dimmedOpacity; to: 1; duration: Motion.extraLongMs * 2; easing.type: Easing.InOutSine }
        }
    }
}
