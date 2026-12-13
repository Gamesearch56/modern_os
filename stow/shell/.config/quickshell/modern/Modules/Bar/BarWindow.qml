import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Services"

PanelWindow {
    id: root

    readonly property bool vertical: BarLayout.position === "left" || BarLayout.position === "right"
    readonly property real _edge: BarLayout.edge
    readonly property real _end: BarLayout.endGap ?? Tokens.spacing.sm
    readonly property bool _auto: !!(BarLayout.autoHide)
    // Only the bezel. A wider band steals clicks from the window behind it.
    readonly property real _hot: Tokens.spacing.xs
    readonly property bool _edgeOnly: root._auto && !root._shown && !root._slidingOut
    readonly property bool _hold: Popups.openCount > 0
    readonly property bool _cover: Hypr.focusedFullscreen
    // A window dragged to this edge (the bar cannot see the drag itself).
    readonly property bool _dragPeek: root._auto && WorkspaceDrop.revealScreen.length > 0
        && !!root.screen && WorkspaceDrop.revealScreen === root.screen.name
    readonly property bool _shown: !root._cover && (!root._auto || root._peek || root._hold || root._dragPeek)
    readonly property string _layoutKey: String(BarLayout.position || "top")
    readonly property real _fullH: BarLayout.strip
    readonly property real _fullW: BarLayout.strip
    function slotIds(which: string): var {
        void Config.generation;
        if (which === "center")
            return (Config.bar.center || []).slice();
        if (which === "right") {
            // The privacy dot is not a pickable widget: it leads the right
            // island whenever the mic, a camera or the screen is in use.
            const right = (Config.bar.right || []).slice();
            return PrivacyWatch.active ? ["privacy"].concat(right) : right;
        }
        return (Config.bar.left || []).slice();
    }

    property bool _peek: false
    property bool _slidingOut: false
    property real _slide: 0
    // Off until the saved auto-hide choice is known, so a hidden strip
    // starts hidden instead of sliding away after the shell starts.
    property bool _settled: false
    readonly property bool _loaded: Config.loaded

    anchors.top: BarLayout.position !== "bottom"
    anchors.bottom: BarLayout.position !== "top"
    anchors.left: BarLayout.position !== "right"
    anchors.right: BarLayout.position !== "left"
    // Stay full size while tucked away. Shrinking the surface to a hairline
    // drops the pointer and the bar never comes back.
    implicitHeight: root.vertical ? 0 : root._fullH
    implicitWidth: root.vertical ? root._fullW : 0
    // Same as the dock: a reload can keep a Normal zone that a later 0
    // does not replace. Ignore is what actually clears it.
    readonly property bool _reserve: !root._cover && !root._auto
    readonly property real _zone: root._reserve ? BarLayout.exclusive : 0
    function _applyZone() {
        if (!root._reserve) {
            root.exclusionMode = ExclusionMode.Ignore;
            return;
        }
        root.exclusionMode = ExclusionMode.Ignore;
        root.exclusiveZone = Math.round(Math.max(0, root._zone));
    }
    on_ZoneChanged: Qt.callLater(root._applyZone)
    mask: Region {
        x: root._edgeOnly && BarLayout.position === "right" ? Math.max(0, root._fullW - root._hot) : 0
        y: root._edgeOnly && BarLayout.position === "bottom" ? Math.max(0, root._fullH - root._hot) : 0
        width: root.vertical
            ? (root._edgeOnly ? root._hot : root._fullW)
            : Math.max(root.width, root.screen ? root.screen.width : 0)
        height: root.vertical
            ? Math.max(root.height, root.screen ? root.screen.height : 0)
            : (root._edgeOnly ? root._hot : root._fullH)
    }
    visible: Config.loaded && !root._cover
    // Clear on every GPU. A desktop GPU frosts this layer. A virtual
    // GPU cannot blur without painting black, and a surface tint across
    // the whole strip is that black band. The islands carry their own wash.
    color: "transparent"
    focusable: Popups.active !== null

    Behavior on _slide {
        enabled: root._settled
        NumberAnimation {
            duration: Motion.extraLongMs
            easing.bezierCurve: Motion.easingEmphasizedDecelerate
        }
    }

    on_ShownChanged: {
        if (root._shown) {
            hideSettle.stop();
            root._slidingOut = false;
            root._slide = 0;
        } else {
            root._slidingOut = true;
            root._slide = 1;
            hideSettle.restart();
        }
    }
    on_LayoutKeyChanged: {
        layoutLoader.active = false;
        Qt.callLater(() => {
            layoutLoader.active = true;
        });
    }
    on_AutoChanged: {
        if (!root._auto) {
            hideTimer.stop();
            hideSettle.stop();
            root._peek = false;
            root._slidingOut = false;
            root._slide = 0;
        } else if (barHover.hovered || root._hold) {
            hideTimer.stop();
            root._peek = true;
        } else
            root._peek = false;
    }
    on_HoldChanged: {
        if (root._hold) {
            hideTimer.stop();
            root._peek = true;
        } else if (root._auto && !barHover.hovered)
            hideTimer.restart();
    }

    Component.onCompleted: {
        Popups.registerBar(root);
        if (!root._shown)
            root._slide = 1;
        Qt.callLater(root._applyZone);
        if (root._loaded)
            root._settle();
    }
    on_LoadedChanged: if (root._loaded) Qt.callLater(root._settle)
    function _settle() {
        root._slidingOut = false;
        root._slide = root._shown ? 0 : 1;
        root._settled = true;
    }
    Component.onDestruction: Popups.unregisterBar(root)

    Timer {
        id: hideTimer
        interval: Math.max(Motion.mediumMs, 1)
        onTriggered: {
            if (!root._auto || root._hold || barHover.hovered)
                return;
            root._peek = false;
        }
    }
    Timer {
        id: hideSettle
        interval: Math.max(Motion.extraLongMs, 1)
        onTriggered: {
            if (!root._shown)
                root._slidingOut = false;
        }
    }

    Item {
        anchors.fill: parent

        HoverHandler {
            id: barHover
            cursorShape: undefined
            onHoveredChanged: {
                if (hovered) {
                    hideTimer.stop();
                    root._peek = true;
                } else if (root._auto && !root._hold) {
                    hideTimer.restart();
                }
            }
        }

        Item {
            id: chrome
            // Workspace chips publish their spot without this slide.
            objectName: "barSlide"
            width: parent.width
            height: parent.height
            x: root.vertical ? root._slide * (BarLayout.position === "right" ? root._fullW : -root._fullW) : 0
            y: root.vertical ? 0 : root._slide * (BarLayout.position === "bottom" ? root._fullH : -root._fullH)
            clip: true

            Loader {
                id: layoutLoader
                anchors.fill: parent
                anchors.topMargin: root._shown || root._slidingOut ? (root.vertical ? root._end : root._edge) : 0
                anchors.bottomMargin: root._shown || root._slidingOut ? (root.vertical ? root._end : root._edge) : 0
                anchors.leftMargin: root._shown || root._slidingOut ? (root.vertical ? root._edge : root._end) : 0
                anchors.rightMargin: root._shown || root._slidingOut ? (root.vertical ? root._edge : root._end) : 0
                active: true
                sourceComponent: root.vertical ? vertComp : horizComp
            }
        }

        LaunchBusy { anchors.fill: parent }
    }

    Component {
        id: horizComp
        Item {
            anchors.fill: parent

            RowLayout {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: BarLayout.thickness
                spacing: Tokens.spacing.sm

                IslandRow {
                    ids: root.slotIds("left")
                    barScreen: root.screen
                }
            }

            IslandRow {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                ids: root.slotIds("center")
                barScreen: root.screen
            }

            IslandRow {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                ids: root.slotIds("right")
                barScreen: root.screen
            }
        }
    }

    Component {
        id: vertComp
        Item {
            anchors.fill: parent

            ColumnLayout {
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: BarLayout.thickness
                spacing: Tokens.spacing.sm

                IslandRow {
                    vertical: true
                    ids: root.slotIds("left")
                    barScreen: root.screen
                }
            }

            IslandRow {
                vertical: true
                anchors.verticalCenter: parent.verticalCenter
                anchors.horizontalCenter: parent.horizontalCenter
                ids: root.slotIds("center")
                barScreen: root.screen
            }

            IslandRow {
                vertical: true
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                ids: root.slotIds("right")
                barScreen: root.screen
            }
        }
    }
}
