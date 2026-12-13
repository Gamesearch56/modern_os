// Bar menu on the same layer-shell host as the Super+N control panel
// so Hyprland's quickshell-blur and the surface wash match. PopupWindow
// (BarPopup) stays for hover pills — those must not claim focus.
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import "../../Commons"
import "../../Widgets"
import "../../Services"

PanelWindow {
    id: root

    property bool open: false
    property int elevation: 0
    property int hAlign: Qt.AlignLeft
    property Item anchorItem: null
    property var barScreen: null
    property real padding: Tokens.spacing.md
    property real panelWidth: Tokens.spacing.xxl * 14
    property real panelHeight: Tokens.spacing.xxl * 12
    default property alias content: card.content

    signal grabReady()

    readonly property real _gap: BarLayout.endGap ?? Tokens.spacing.md
    readonly property bool _barBottom: BarLayout.position === "bottom"
    readonly property bool _barLeft: BarLayout.position === "left"
    readonly property bool _barRight: BarLayout.position === "right"
    readonly property bool _side: root._barLeft || root._barRight

    visible: root.open
    screen: root.barScreen
    color: "transparent"
    // A fullscreen transparent layer is what a virtual GPU paints black
    // across the desktop. There the window is only the card. A desktop
    // GPU keeps the full layer so a click outside the card dismisses it.
    readonly property bool _soft: Chrome.softwareGpu
    anchors.top: true
    anchors.left: true
    anchors.right: !root._soft
    anchors.bottom: !root._soft
    implicitWidth: root._soft ? root.panelWidth : 0
    implicitHeight: root._soft ? root.panelHeight : 0
    margins.left: root._soft ? root._place().x : 0
    margins.top: root._soft ? root._place().y : 0
    exclusionMode: ExclusionMode.Ignore
    focusable: true
    aboveWindows: true
    WlrLayershell.layer: WlrLayer.Overlay

    function _anchorLocal() {
        const p = root.anchorItem;
        if (!p)
            return Qt.point(root._gap, root._gap);
        const g = p.mapToGlobal(0, 0);
        const o = chrome.mapToGlobal(0, 0);
        return Qt.point(g.x - o.x, g.y - o.y);
    }

    // mapToGlobal on a layer-shell window stays at the screen origin
    // under the software scene graph, so every panel opened at the
    // top-left. The layout x/y chain is the widget's real place.
    // Bar widgets are drawn scaled (BarIsland's Scale transform): each
    // step's offset counts at the scale of the items above it.
    function _local(item: var): point {
        const r = root._loc(item);
        return Qt.point(r.x, r.y);
    }

    function _loc(item: var): var {
        const chain = [];
        let it = item;
        const win = item && item.Window ? item.Window.window : null;
        const stop = win ? win.contentItem : null;
        while (it && it !== stop) {
            chain.push(it);
            it = it.parent;
        }
        let x = 0;
        let y = 0;
        let k = 1;
        for (let i = chain.length - 1; i >= 0; i--) {
            x += chain[i].x * k;
            y += chain[i].y * k;
            const bs = chain[i].barScale; // BarIsland's scaled Grid
            if (typeof bs === "number" && bs > 0)
                k *= bs;
        }
        return { x: x, y: y, k: k };
    }

    // The anchor's size on screen.
    function _pw(p: var): real { return p.width * root._loc(p).k; }
    function _ph(p: var): real { return p.height * root._loc(p).k; }

    function _place(): point {
        root.open;
        const s = root.screen;
        const sw = s ? s.width : root.panelWidth;
        const sh = s ? s.height : root.panelHeight;
        const p = root.anchorItem;
        let x = root._gap;
        let y = root._gap;
        if (p) {
            const local = root._local(p);
            const win = p.Window.window;
            const edge = BarLayout.position;
            const ww = win ? win.width : sw;
            const wh = win ? win.height : sh;
            let ax = local.x;
            let ay = local.y;
            if (edge === "bottom")
                ay = Math.max(0, sh - wh) + local.y;
            else if (edge === "right")
                ax = Math.max(0, sw - ww) + local.x;
            if (root._barRight)
                x = sw - root.panelWidth - root._gap;
            else if (root._barLeft)
                x = root._gap;
            else if (root.hAlign === Qt.AlignRight)
                x = ax + root._pw(p) - root.panelWidth;
            else if (root.hAlign === Qt.AlignHCenter)
                x = ax + (root._pw(p) - root.panelWidth) / 2;
            else
                x = ax;
            if (root._barBottom)
                y = ay - root.panelHeight;
            else if (!root._side)
                y = ay + root._ph(p) + root._gap;
            else
                y = ay;
        }
        const maxX = Math.max(root._gap, sw - root.panelWidth - root._gap);
        const maxY = Math.max(0, sh - root.panelHeight);
        return Qt.point(Math.max(root._gap, Math.min(x, maxX)), Math.max(0, Math.min(y, maxY)));
    }

    function _cardX(): real {
        const w = root.panelWidth;
        const maxX = Math.max(root._gap, chrome.width - w - root._gap);
        if (root._barLeft)
            return root._gap;
        if (root._barRight)
            return maxX;
        const p = root.anchorItem;
        if (!p)
            return root._gap;
        const loc = root._anchorLocal();
        let x = loc.x;
        if (root.hAlign === Qt.AlignRight)
            x = loc.x + root._pw(p) - w;
        else if (root.hAlign === Qt.AlignHCenter)
            x = loc.x + (root._pw(p) - w) / 2;
        return Math.max(root._gap, Math.min(x, maxX));
    }

    function _cardY(): real {
        const h = root.panelHeight;
        if (root._barBottom)
            return chrome.height - h;
        if (!root._side)
            return 0;
        const p = root.anchorItem;
        if (!p)
            return root._gap;
        const y = root._anchorLocal().y;
        return Math.max(root._gap, Math.min(y, chrome.height - h - root._gap));
    }

    onOpenChanged: {
        if (root.open) {
            Popups.opened(root);
            Qt.callLater(() => {
                if (!root.open)
                    return;
                keyGrab.active = true;
                root.grabReady();
            });
        } else {
            keyGrab.active = false;
            Popups.closed(root);
        }
    }

    Item {
        id: overlay
        anchors.fill: parent

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            HoverHandler {
                cursorShape: Qt.PointingHandCursor
            }
            onClicked: root.open = false
        }

        Item {
            id: chrome
            anchors.fill: parent
            anchors.topMargin: root._soft ? 0 : (BarLayout.position === "top" ? BarLayout.windowInset : 0)
            anchors.bottomMargin: root._soft ? 0 : (BarLayout.position === "bottom" ? BarLayout.windowInset : 0)
            anchors.leftMargin: root._soft ? 0 : (BarLayout.position === "left" ? BarLayout.windowInset : 0)
            anchors.rightMargin: root._soft ? 0 : (BarLayout.position === "right" ? BarLayout.windowInset : 0)

            MPanelSurface {
                id: host
            x: root._soft ? 0 : root._cardX()
            y: root._soft ? 0 : root._cardY()
            width: root.panelWidth
            height: root.panelHeight
            scale: Motion.overlayScale(root.open)
            transformOrigin: root._barBottom ? Item.Bottom : Item.Top

            MouseArea {
                anchors.fill: parent
                onClicked: {}
            }

            MCard {
                id: card
                anchors.fill: parent
                level: root.elevation
                padding: root.padding
                color: "transparent"
                radius: Tokens.radius.medium
                borderWidth: 0
            }

            Behavior on scale {
                enabled: Motion.overlaysZoom
                NumberAnimation {
                    duration: Motion.mediumMs
                    easing.bezierCurve: root.open ? Motion.easingEmphasizedDecelerate : Motion.easingEmphasizedAccelerate
                }
            }
        }
        }
    }

    HyprlandFocusGrab {
        id: keyGrab
        windows: Popups.grabWindows(root, root.screen)
        onCleared: {
            if (root.open)
                root.open = false;
        }
        onActiveChanged: {
            if (keyGrab.active)
                root.grabReady();
        }
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.ApplicationShortcut
        enabled: root.open
        onActivated: root.open = false
    }

    Connections {
        target: Popups
        function onCloseRequested() {
            root.open = false;
        }
        function onExclusive(keeper) {
            if (root !== keeper && root.open)
                root.open = false;
        }
    }
}
