// Bar strip vs Hyprland exclusive zone. gaps_out must not stack under
// the bar; overlays use windowInset so they share the tiled window top.
// windowPad is the extra gap between that line and the bar strip.
// Nested bar numbers do not notify when config.json reloads, so every
// reader goes through these properties. A drag sets live* first; once
// the saved value catches up, the preview drops away.
pragma Singleton

import Quickshell
import QtQuick

Singleton {
    id: root

    property real liveHeight: -1
    property real livePadding: -1
    property real liveEdge: -1
    property real liveEnd: -1
    property string livePosition: ""
    property int liveAutoHide: -1
    // Last saved numbers this generation saw. A preview stays only while
    // the file still has that value (the write has not landed). When the
    // file moves — the write catching up, or Restore — the preview drops.
    property real _seenHeight: -1
    property real _seenPadding: -1
    property real _seenEdge: -1
    property real _seenEnd: -1
    property string _seenPosition: ""
    property int _seenAutoHide: -1

    property int _generation: Config.generation
    on_GenerationChanged: Qt.callLater(root._settle)
    Component.onCompleted: root._capture()

    function _capture() {
        const height = Number(Config.bar.height || 38);
        const pad = Number(Config.bar.padding ?? 8);
        const edge = Number(Config.bar.edgeGap ?? 8);
        const end = Number(Config.bar.endGap ?? 8);
        const pos = String(Config.bar.position || "top");
        const hide = Config.bar.autoHide === true ? 1 : 0;
        if (root.liveHeight >= 0 && Math.round(root.liveHeight) !== Math.round(height))
            root.liveHeight = -1;
        if (root.livePadding >= 0 && Math.round(root.livePadding) !== Math.round(pad))
            root.livePadding = -1;
        if (root.liveEdge >= 0 && Math.round(root.liveEdge) !== Math.round(edge))
            root.liveEdge = -1;
        if (root.liveEnd >= 0 && Math.round(root.liveEnd) !== Math.round(end))
            root.liveEnd = -1;
        if (root.livePosition.length > 0 && root.livePosition !== pos)
            root.livePosition = "";
        if (root.liveAutoHide >= 0 && root.liveAutoHide !== hide)
            root.liveAutoHide = -1;
        root._seenHeight = height;
        root._seenPadding = pad;
        root._seenEdge = edge;
        root._seenEnd = end;
        root._seenPosition = pos;
        root._seenAutoHide = hide;
    }

    function _dropNum(live, saved, seen) {
        if (live < 0 || seen < 0)
            return live;
        if (Math.round(live) === Math.round(saved) || Math.round(saved) !== Math.round(seen))
            return -1;
        return live;
    }

    function _settle() {
        const height = Number(Config.bar.height || 38);
        const pad = Number(Config.bar.padding ?? 8);
        const edge = Number(Config.bar.edgeGap ?? 8);
        const end = Number(Config.bar.endGap ?? 8);
        const pos = String(Config.bar.position || "top");
        const hide = Config.bar.autoHide === true ? 1 : 0;
        root.liveHeight = root._dropNum(root.liveHeight, height, root._seenHeight);
        root.livePadding = root._dropNum(root.livePadding, pad, root._seenPadding);
        root.liveEdge = root._dropNum(root.liveEdge, edge, root._seenEdge);
        root.liveEnd = root._dropNum(root.liveEnd, end, root._seenEnd);
        if (root.livePosition.length > 0 && root._seenPosition.length > 0
                && (root.livePosition === pos || pos !== root._seenPosition))
            root.livePosition = "";
        if (root.liveAutoHide >= 0 && root._seenAutoHide >= 0
                && ((root.liveAutoHide === 1) === (hide === 1) || hide !== root._seenAutoHide))
            root.liveAutoHide = -1;
        root._seenHeight = height;
        root._seenPadding = pad;
        root._seenEdge = edge;
        root._seenEnd = end;
        root._seenPosition = pos;
        root._seenAutoHide = hide;
    }

    // Settings → Bar → Skalieren (bar.height, px at 100 %) scales the
    // widgets as a whole. bar.padding, the room around each widget's icon
    // or text inside its pill, has no control in Settings (default 8).
    readonly property real size: {
        void Config.generation;
        const saved = Number(Config.bar.height || 38);
        if (root.liveHeight >= 0 && Math.round(root.liveHeight) !== Math.round(saved))
            return root.liveHeight;
        return saved;
    }
    readonly property real padding: {
        void Config.generation;
        const saved = Number(Config.bar.padding ?? 8);
        if (root.livePadding >= 0 && Math.round(root.livePadding) !== Math.round(saved))
            return root.livePadding;
        return saved;
    }
    // A widget's icon or text line, before scaling.
    readonly property real content: 20
    // What the widgets lay out in (unscaled): content plus padding.
    readonly property real height: root.content + root.padding * 2
    // BarIsland scales its widgets by this; 36 px is 100 %.
    readonly property real scale: Math.max(0.5, root.size / 36)
    // The pills' real thickness on screen.
    readonly property real thickness: Math.round(root.height * root.scale)
    readonly property real edgeGap: {
        void Config.generation;
        const saved = Number(Config.bar.edgeGap ?? 8);
        if (root.liveEdge >= 0 && Math.round(root.liveEdge) !== Math.round(saved))
            return root.liveEdge;
        return saved;
    }
    readonly property real endGap: {
        void Config.generation;
        const saved = Number(Config.bar.endGap ?? 8);
        if (root.liveEnd >= 0 && Math.round(root.liveEnd) !== Math.round(saved))
            return root.liveEnd;
        return saved;
    }
    readonly property string position: {
        void Config.generation;
        const saved = String(Config.bar.position || "top");
        if (root.livePosition.length > 0 && root.livePosition !== saved)
            return root.livePosition;
        return saved;
    }
    readonly property bool autoHide: {
        void Config.generation;
        const saved = Config.bar.autoHide === true;
        if (root.liveAutoHide < 0)
            return saved;
        const live = root.liveAutoHide === 1;
        return live === saved ? saved : live;
    }

    readonly property real edge: root.edgeGap
    readonly property real strip: root.thickness + root.edge * 2
    readonly property real windowPad: Tokens.spacing.xxs + Tokens.stroke.hairline
    // Hyprland's gap on the bar's edge (top, bottom, or the sides).
    readonly property real screenGap: {
        const w = Config.windows || {};
        const side = Number(w.gapsOut ?? 10);
        return root.vertical ? side : Number(w.gapsVertical ?? side);
    }
    readonly property real exclusive: root.autoHide
        ? 0 : Math.max(0, root.strip + root.windowPad - root.screenGap)
    readonly property real windowInset: root.strip + root.windowPad
    readonly property real popupGap: root.edge + root.windowPad
    readonly property bool vertical: root.position === "left" || root.position === "right"
}
