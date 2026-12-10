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
    // Across the edge: the bar strip, or the dock's icons plus a margin.
    readonly property real _depth: root._bar ? BarLayout.strip : DockLayout.cross + root._pad * 2
    readonly property real _gap: root._bar ? 0 : Math.max(0, DockLayout.screenGap - root._pad)
    // Along the edge: the whole bar, or the dock's pinned apps.
    readonly property real _length: {
        if (root._bar)
            return root._side ? root.height : root.width;
        const n = Math.max(1, Dock.apps().length);
        const len = n * DockLayout.iconSize + (n - 1) * DockLayout.gap + DockLayout.pad * 2 + root._pad * 2;
        return Math.min(len, root._side ? root.height : root.width);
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
