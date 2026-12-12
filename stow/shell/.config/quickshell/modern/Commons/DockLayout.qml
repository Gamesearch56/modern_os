pragma Singleton

import Quickshell
import QtQuick

// The dock never stores an edge. It sits opposite the bar, and a live
// preview drops away once the saved value matches.

Singleton {
    id: root

    property real liveIconSize: -1
    property real livePad: -1
    property real liveGap: -1
    property int liveEnabled: -1
    property int liveAutoHide: -1
    property int liveShowNames: -1
    property string liveTheme: ""
    property string liveHover: ""
    // Instant preview for the two switches; dropped once the file agrees.
    property int liveBackground: -1
    property int liveAllApps: -1
    readonly property bool background: root.liveBackground >= 0 ? root.liveBackground === 1
        : !!(Config.dock && Config.dock.background === true)
    readonly property bool allApps: root.liveAllApps >= 0 ? root.liveAllApps === 1
        : !(Config.dock && Config.dock.allApps === false)
    readonly property Connections _switchesSaved: Connections {
        target: Config
        function onGenerationChanged() { root._settleSwitches(); }
    }
    function _settleSwitches() {
        const node = Config.dock || {};
        if (root.liveBackground >= 0 && (node.background === true) === (root.liveBackground === 1))
            root.liveBackground = -1;
        if (root.liveAllApps >= 0 && (node.allApps !== false) === (root.liveAllApps === 1))
            root.liveAllApps = -1;
    }

    // A preview stays only while the file still has the value from the
    // previous load (the write has not landed). When the file moves —
    // the write catching up, or Restore — the preview drops. Clearing on
    // every reload snapped the dock off before that write was visible.
    property real _seenIcon: -1
    property real _seenPad: -1
    property real _seenGap: -1
    property int _seenEnabled: -1
    property int _seenAutoHide: -1
    property int _seenNames: -1
    property string _seenTheme: ""
    property string _seenHover: ""
    property int _generation: Config.generation
    on_GenerationChanged: Qt.callLater(root._settle)
    Component.onCompleted: root._capture()

    function _capture() {
        const node = Config.dock || {};
        const enabled = node.enabled === true ? 1 : 0;
        const autoHide = node.autoHide === true ? 1 : 0;
        const names = node.showNames === true ? 1 : 0;
        const theme = String(node.theme || "floating");
        const hover = String(node.hover || "zoom");
        const size = Number(node.iconSize);
        const pad = Number(node.pad);
        const gap = Number(node.gap);
        if (root.liveEnabled >= 0 && root.liveEnabled !== enabled)
            root.liveEnabled = -1;
        if (root.liveAutoHide >= 0 && root.liveAutoHide !== autoHide)
            root.liveAutoHide = -1;
        if (root.liveShowNames >= 0 && root.liveShowNames !== names)
            root.liveShowNames = -1;
        if (root.liveTheme.length > 0 && root.liveTheme !== theme)
            root.liveTheme = "";
        if (root.liveHover.length > 0 && root.liveHover !== hover)
            root.liveHover = "";
        if (root.liveIconSize >= 0 && Math.round(root.liveIconSize) !== Math.round(size))
            root.liveIconSize = -1;
        if (root.livePad >= 0 && Math.round(root.livePad) !== Math.round(pad))
            root.livePad = -1;
        if (root.liveGap >= 0 && Math.round(root.liveGap) !== Math.round(gap))
            root.liveGap = -1;
        root._seenEnabled = enabled;
        root._seenAutoHide = autoHide;
        root._seenNames = names;
        root._seenTheme = theme;
        root._seenHover = hover;
        root._seenIcon = size;
        root._seenPad = pad;
        root._seenGap = gap;
    }

    function _dropNum(live, saved, seen) {
        if (live < 0 || seen < 0)
            return live;
        if (Math.round(live) === Math.round(saved) || Math.round(saved) !== Math.round(seen))
            return -1;
        return live;
    }

    function _dropFlag(live, savedOn, seen) {
        if (live < 0 || seen < 0)
            return live;
        const on = live === 1;
        if (on === savedOn || (savedOn ? 1 : 0) !== seen)
            return -1;
        return live;
    }

    function _settle() {
        const node = Config.dock;
        if (!node)
            return;
        const enabled = node.enabled === true;
        const autoHide = node.autoHide === true;
        const names = node.showNames === true;
        const theme = String(node.theme || "floating");
        const hover = String(node.hover || "zoom");
        const size = Number(node.iconSize);
        const pad = Number(node.pad);
        const gap = Number(node.gap);
        root.liveEnabled = root._dropFlag(root.liveEnabled, enabled, root._seenEnabled);
        root.liveAutoHide = root._dropFlag(root.liveAutoHide, autoHide, root._seenAutoHide);
        root.liveShowNames = root._dropFlag(root.liveShowNames, names, root._seenNames);
        if (root.liveTheme.length > 0 && root._seenTheme.length > 0
                && (root.liveTheme === theme || theme !== root._seenTheme))
            root.liveTheme = "";
        if (root.liveHover.length > 0 && root._seenHover.length > 0
                && (root.liveHover === hover || hover !== root._seenHover))
            root.liveHover = "";
        root.liveIconSize = root._dropNum(root.liveIconSize, size, root._seenIcon);
        root.livePad = root._dropNum(root.livePad, pad, root._seenPad);
        root.liveGap = root._dropNum(root.liveGap, gap, root._seenGap);
        root._seenEnabled = enabled ? 1 : 0;
        root._seenAutoHide = autoHide ? 1 : 0;
        root._seenNames = names ? 1 : 0;
        root._seenTheme = theme;
        root._seenHover = hover;
        root._seenIcon = size;
        root._seenPad = pad;
        root._seenGap = gap;
    }

    function opposite(edge: string): string {
        if (edge === "bottom")
            return "top";
        if (edge === "left")
            return "right";
        if (edge === "right")
            return "left";
        return "bottom";
    }

    // A config written before the dock existed has no dock object yet.
    readonly property bool enabled: {
        void Config.generation;
        const node = Config.dock;
        const saved = !!(node && node.enabled === true);
        if (root.liveEnabled < 0)
            return saved;
        const live = root.liveEnabled === 1;
        return live === saved ? saved : live;
    }
    readonly property real iconSize: {
        void Config.generation;
        const node = Config.dock;
        const raw = node && node.iconSize !== undefined ? Number(node.iconSize) : Tokens.spacing.xl * 2;
        const saved = raw > 0 ? raw : Tokens.icon.lg;
        if (root.liveIconSize >= 0 && Math.round(root.liveIconSize) !== Math.round(saved))
            return root.liveIconSize;
        return saved;
    }
    readonly property bool autoHide: {
        void Config.generation;
        const node = Config.dock;
        const saved = !!(node && node.autoHide === true);
        if (root.liveAutoHide < 0)
            return saved;
        const live = root.liveAutoHide === 1;
        return live === saved ? saved : live;
    }
    readonly property bool showNames: {
        void Config.generation;
        const node = Config.dock;
        const saved = !!(node && node.showNames === true);
        if (root.liveShowNames < 0)
            return saved;
        const live = root.liveShowNames === 1;
        return live === saved ? saved : live;
    }
    readonly property string theme: {
        void Config.generation;
        const node = Config.dock;
        const saved = node && node.theme ? String(node.theme) : "floating";
        if (root.liveTheme.length > 0 && root.liveTheme !== saved)
            return root.liveTheme;
        return saved;
    }
    readonly property string hover: {
        void Config.generation;
        const node = Config.dock;
        const saved = node && node.hover ? String(node.hover) : "zoom";
        if (root.liveHover.length > 0 && root.liveHover !== saved)
            return root.liveHover;
        return saved;
    }
    readonly property real pad: {
        void Config.generation;
        const node = Config.dock;
        const raw = node && node.pad !== undefined ? Number(node.pad) : Tokens.spacing.sm;
        const saved = raw >= 0 ? raw : Tokens.spacing.sm;
        if (root.livePad >= 0 && Math.round(root.livePad) !== Math.round(saved))
            return root.livePad;
        return saved;
    }
    readonly property real gap: {
        void Config.generation;
        const node = Config.dock;
        const raw = node && node.gap !== undefined ? Number(node.gap) : Tokens.spacing.sm;
        const saved = raw >= 0 ? raw : Tokens.spacing.sm;
        if (root.liveGap >= 0 && Math.round(root.liveGap) !== Math.round(saved))
            return root.liveGap;
        return saved;
    }
    readonly property string position: root.opposite(BarLayout.position)
    readonly property bool vertical: root.position === "left" || root.position === "right"
    readonly property real nameBand: root.showNames && !root.vertical
        ? Typography.style("labelMedium").lineHeight + Tokens.spacing.sm : 0
    // With the background on, the panel hugs the icons (backMargin around
    // each icon's own spacing) and the pad is the room outside it, between
    // the panel and the screen edge and beyond it.
    readonly property real backMargin: Tokens.spacing.sm
    readonly property real backCross: root.iconSize + Tokens.spacing.sm + root.nameBand + root.backMargin * 2
    readonly property real cross: root.background ? root.pad * 2 + root.backCross
        : root.pad * 2 + root.iconSize + root.nameBand
    // Same gap Hyprland leaves around windows, above and below the dock.
    readonly property real screenGap: {
        void Config.generation;
        const node = Config.windows || {};
        const side = node.gapsOut !== undefined ? Number(node.gapsOut) : 10;
        const raw = root.vertical ? side : Number(node.gapsVertical ?? side);
        return raw >= 0 ? raw : 10;
    }
    // Clear space past a top or bottom strip for a pin that hops while
    // its program opens (and pops when it arrives). The dock surface is
    // this much taller there; it lets every click through.
    readonly property real hopRoom: root.vertical || Motion.scale === 0 ? 0
        : Math.ceil(root.iconSize * (Motion.dockHop + (Motion.dockLand - 1) / 2) * Motion.dockLaunchGrow)
    // How far a pin hops: a side column clips its pins, so it stays in the pad.
    readonly property real hop: root.vertical ? Math.max(0, (root.cross - root.iconSize) / 2 - Tokens.spacing.xxs)
        : root.iconSize * Motion.dockHop
    readonly property real peek: Tokens.spacing.xs
    readonly property real windowPad: Tokens.spacing.xxs + Tokens.stroke.hairline
    readonly property real exclusive: !root.enabled || root.autoHide
        ? 0 : Math.max(0, root.cross + root.windowPad - root.screenGap)
}
