import QtQuick
import "../../Commons"
import "../../Services"

// The part of the screen a tour step is about: the bar strip, the dock's
// row of icons, or the window the step opened (Tour.spot). null when the
// step marks nothing; the backdrop then dims everything below the panels.
QtObject {
    id: root

    property real width: 0
    property real height: 0
    readonly property string mark: Tour.mark

    readonly property real _pad: Tokens.spacing.sm
    readonly property string _edge: root.mark === "bar" ? BarLayout.position
        : root.mark === "dock" ? DockLayout.position : ""
    readonly property bool _side: root._edge === "left" || root._edge === "right"
    readonly property real _depth: root.mark === "bar" ? BarLayout.strip : DockLayout.cross + root._pad
    // Along the edge: the whole bar, or the dock's row of icons.
    readonly property real _length: {
        const full = root._side ? root.height : root.width;
        if (root.mark === "bar")
            return full;
        const n = Math.max(1, Dock.apps().length);
        const row = Dock.rowLength > 0 ? Dock.rowLength
            : n * DockLayout.iconSize + (n - 1) * DockLayout.gap;
        return Math.min(row + DockLayout.pad * 2 + root._pad * 2, full);
    }

    readonly property var rect: {
        if (root.mark === "window") {
            const r = Tour.spot.rect;
            return r ? { x: r.x - root._pad, y: r.y - root._pad, w: r.w + root._pad * 2, h: r.h + root._pad * 2 } : null;
        }
        if (!root._edge.length || root.width <= 0)
            return null;
        const w = root._side ? root._depth : root._length;
        const h = root._side ? root._length : root._depth;
        return {
            x: root._edge === "left" ? 0 : root._edge === "right" ? root.width - w : (root.width - w) / 2,
            y: root._edge === "top" ? 0 : root._edge === "bottom" ? root.height - h : (root.height - h) / 2,
            w: w, h: h
        };
    }
}
