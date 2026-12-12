import QtQuick
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

Item {
    id: root
    property var barScreen: null
    implicitWidth: BarLayout.vertical ? BarLayout.height : (root._content + root._inset * 2)
    implicitHeight: BarLayout.vertical ? (root._content + root._inset * 2) : BarLayout.height
    width: implicitWidth
    height: implicitHeight
    clip: true

    readonly property real _inset: Tokens.spacing.xs
    readonly property real _chip: BarLayout.height - root._inset * 2
    readonly property real _addSize: Tokens.spacing.xl
    readonly property int _n: (root.ids || []).length
    readonly property real _content: {
        const n = root._n;
        const add = root.canAdd ? 1 : 0;
        if (n + add <= 0)
            return 0;
        return n * root._chip + (root.canAdd ? root._addSize : 0)
            + Math.max(0, n + add - 1) * Tokens.spacing.xs;
    }

    readonly property var ids: {
        void Hypr.workspaces;
        void Hypr.monitors;
        void Hypr.focusedWorkspace;
        void Hypr.toplevels;
        return Hypr.workspaceIdsFor(root.barScreen);
    }

    readonly property int activeId: {
        void Hypr.workspaces;
        void Hypr.monitors;
        void Hypr.focusedWorkspace;
        const range = Hypr.reservedRange(root.barScreen);
        if (!range) {
            const shown = root.ids || [];
            for (let i = 0; i < shown.length; i++) {
                const id = Number(shown[i]);
                if (Hypr.isActiveOnScreen(root.barScreen, id))
                    return id;
            }
            return 0;
        }
        for (let id = range.from; id <= range.to; id++) {
            if (Hypr.isActiveOnScreen(root.barScreen, id))
                return id;
        }
        return 0;
    }

    // Fixed: first unused id after the active one in this monitor's
    // five-slot range, else the first gap before it. Dynamic: first free
    // global id (opens on the monitor under the cursor).
    readonly property int nextId: {
        void Hypr.workspaces;
        void Hypr.monitors;
        void Hypr.focusedWorkspace;
        void Hypr.toplevels;
        void Config.monitors;
        const mode = Config.monitors?.workspaceMode || "dynamic";
        if (mode !== "fixed")
            return Hypr.nextFreeWorkspaceId();
        const range = Hypr.reservedRange(root.barScreen);
        if (!range || root.activeId <= 0)
            return 0;
        const taken = ({});
        const shown = root.ids || [];
        for (let i = 0; i < shown.length; i++)
            taken[Number(shown[i])] = true;
        for (let id = root.activeId + 1; id <= range.to; id++) {
            if (!taken[id])
                return id;
        }
        // Nothing free after the active one: the first gap before it.
        for (let id = range.from; id < root.activeId; id++) {
            if (!taken[id])
                return id;
        }
        return 0;
    }

    function _screenKey(): string {
        const mon = Hypr.monitorForScreen(root.barScreen);
        return mon && mon.name ? String(mon.name) : "";
    }

    function _local(item: var): point {
        let x = 0, y = 0, it = item;
        const win = item && item.Window ? item.Window.window : null;
        const stop = win ? win.contentItem : null;
        while (it && it !== stop) {
            const slid = it.objectName === "barSlide"; // where it sits when shown
            const t = it.transform; // BarIsland draws its widgets scaled
            if (t && t.length && t[0].xScale !== undefined) { x *= t[0].xScale; y *= t[0].yScale; }
            x += slid ? 0 : it.x; y += slid ? 0 : it.y;
            it = it.parent;
        }
        const mon = Hypr.monitorForScreen(root.barScreen);
        const edge = BarLayout.position;
        const sw = root.barScreen ? root.barScreen.width : 0;
        const sh = root.barScreen ? root.barScreen.height : 0;
        const ww = win ? win.width : 0;
        const wh = win ? win.height : 0;
        if (edge === "bottom")
            y += Math.max(0, sh - wh);
        else if (edge === "right")
            x += Math.max(0, sw - ww);
        return Qt.point((mon ? mon.x : 0) + x, (mon ? mon.y : 0) + y);
    }

    function _publish() {
        const out = [];
        for (let i = 0; i < chips.count; i++) {
            const item = chips.itemAt(i);
            if (!item || item.width <= 0)
                continue;
            const p = root._local(item);
            out.push({
                id: item.wsId, x: p.x, y: p.y, w: item.width * BarLayout.scale, h: item.height * BarLayout.scale,
                current: item.current, add: false
            });
        }
        const add = addChip.itemAt(0);
        if (add && root.nextId > 0 && add.width > 0) {
            const p = root._local(add);
            out.push({
                id: root.nextId, x: p.x, y: p.y, w: add.width * BarLayout.scale, h: add.height * BarLayout.scale,
                current: false, add: true
            });
        }
        WorkspaceDrop.publish(root._screenKey(), out);
    }

    function _publishSoon() {
        publishSoon.restart();
    }

    readonly property bool _dropHere: {
        const mon = Hypr.monitorForScreen(root.barScreen);
        if (!mon || WorkspaceDrop.hoverId <= 0)
            return false;
        return WorkspaceDrop.hoverX >= mon.x && WorkspaceDrop.hoverY >= mon.y
            && WorkspaceDrop.hoverX < mon.x + mon.width
            && WorkspaceDrop.hoverY < mon.y + mon.height;
    }

    readonly property string _layoutSig: BarLayout.position + ":" + BarLayout.height
        + ":" + BarLayout.edgeGap + ":" + root.activeId + ":" + root.nextId + ":" + root._n
        + ":" + (Hypr.monitorForScreen(root.barScreen)?.x || 0) + ":" + (Hypr.monitorForScreen(root.barScreen)?.y || 0)
    on_LayoutSigChanged: root._publishSoon()
    onWidthChanged: root._publishSoon()
    onHeightChanged: root._publishSoon()
    onBarScreenChanged: root._publishSoon()
    Component.onCompleted: root._publishSoon()
    Component.onDestruction: WorkspaceDrop.publish(root._screenKey(), [])

    Timer {
        id: publishSoon
        interval: Motion.shortMs
        onTriggered: root._publish()
    }

    Loader {
        active: WorkspaceDrop.hoverId > 0
        source: Qt.resolvedUrl("DropBadge.qml")
        onLoaded: {
            if (item)
                item.barScreen = Qt.binding(() => root.barScreen);
        }
    }

    // Always offered, also from an empty workspace, until every slot of
    // this monitor (fixed: its five) or every id (dynamic) is in use.
    readonly property bool canAdd: root.nextId > 0

    Grid {
        id: row
        anchors.left: BarLayout.vertical ? undefined : parent.left
        anchors.leftMargin: BarLayout.vertical ? 0 : root._inset
        anchors.verticalCenter: BarLayout.vertical ? undefined : parent.verticalCenter
        anchors.horizontalCenter: BarLayout.vertical ? parent.horizontalCenter : undefined
        anchors.top: BarLayout.vertical ? parent.top : undefined
        anchors.topMargin: BarLayout.vertical ? root._inset : 0
        columns: BarLayout.vertical ? 1 : 32
        flow: BarLayout.vertical ? Grid.TopToBottom : Grid.LeftToRight
        spacing: Tokens.spacing.xs
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        Repeater {
            id: chips
            model: root.ids.length

            Item {
                id: chip
                required property int index
                readonly property int wsId: root.ids[index] || 0
                readonly property var ws: Hypr.workspaceById(chip.wsId)
                readonly property bool current: Hypr.isActiveOnScreen(root.barScreen, chip.wsId)
                readonly property bool urgent: !!(chip.ws && chip.ws.urgent)
                readonly property bool dropHere: root._dropHere && !WorkspaceDrop.hoverAdd && WorkspaceDrop.hoverId === chip.wsId

                width: root._chip
                height: root._chip

                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radius.full
                    color: {
                        if (chip.dropHere)
                            return Colors.color.primary;
                        if (chip.current)
                            return Chrome.navSelected.bg;
                        if (chip.urgent)
                            return Colors.color.error;
                        return Colors.color.surfaceContainerHighest;
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radius.full
                    color: Colors.color.primary
                    opacity: chip.current ? 0 : Chrome.stateLayer(hit.containsMouse, false)
                }

                MText {
                    id: label
                    anchors.fill: parent
                    z: 1
                    value: String(chip.wsId)
                    styleName: "labelSmall"
                    elide: Text.ElideNone
                    wrapMode: Text.NoWrap
                    maximumLineCount: 1
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: {
                        if (chip.dropHere)
                            return Colors.color.onPrimary;
                        if (chip.current)
                            return Chrome.navSelected.fg;
                        if (chip.urgent)
                            return Colors.color.onError;
                        return Chrome.navIdle.fg;
                    }
                }

                MouseArea {
                    id: hit
                    anchors.fill: parent
                    z: 2
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton)
                            Hypr.closeWorkspace(chip.wsId);
                        else
                            Hypr.focusWorkspace(chip.wsId);
                    }
                }
            }
        }

        Repeater {
            id: addChip
            model: root.canAdd ? 1 : 0
            MIconButton {
                tip: false
                tabFocus: false
                iconName: "list-add-symbolic"
                key: "bar.workspaceAdd"
                size: root._addSize
                iconSize: Tokens.icon.sm - Tokens.spacing.xxs
                checked: root._dropHere && WorkspaceDrop.hoverAdd
                onClicked: {
                    if (root.nextId > 0)
                        Hypr.focusWorkspace(root.nextId);
                }
            }
        }
    }
}
