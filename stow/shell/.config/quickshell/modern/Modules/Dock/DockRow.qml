import QtQuick
import "../../Commons"
import "../../Services"
import "../../Widgets"

Item {
    id: root

    property bool vertical: false
    property string screenName: ""

    signal pinFocused()

    readonly property bool _dropHere: Dock.dragActive && Dock.hoverKind === "row"
        && Dock.hoverScreen === root.screenName
    readonly property int _dropAt: root._dropHere ? Dock.hoverIndex : -1
    readonly property bool _trash: Dock.trashShown
        && (Dock.dragScreen.length === 0 || Dock.dragScreen === root.screenName)
    readonly property bool _blocked: Dock.dragFromGrid && AppUninstall.blocked

    readonly property var ids: {
        void Config.generation;
        return Dock.apps();
    }
    readonly property real _gap: DockLayout.gap
    on_GapChanged: layout()
    onVerticalChanged: layout()

    // The trash shows before the first pin while a pin is dragged, and the
    // all-apps button sits past the last one. Both count in the size, or a
    // full column clips them and scrolling never reaches them.
    readonly property real _lead: root._trash ? trash.width + Tokens.spacing.md : 0
    readonly property real _tail: DockLayout.allApps ? allApps.width + root._gap : 0
    implicitWidth: root.vertical ? Math.max(host.implicitWidth, trash.width, allApps.width)
        : root._lead + host.implicitWidth + root._tail
    implicitHeight: root.vertical ? root._lead + host.implicitHeight + root._tail
        : Math.max(host.implicitHeight, trash.height, allApps.height)

    function layout() {
        let cursor = 0;
        let cross = 0;
        const n = pins.count;
        for (let i = 0; i < n; i++) {
            const item = pins.itemAt(i);
            if (!item)
                continue;
            if (root.vertical) {
                item.x = 0;
                item.y = Math.round(cursor);
                cursor += Math.round(item.implicitHeight) + root._gap;
                cross = Math.max(cross, item.implicitWidth);
            } else {
                item.x = Math.round(cursor);
                item.y = 0;
                cursor += Math.round(item.implicitWidth) + root._gap;
                cross = Math.max(cross, item.implicitHeight);
            }
        }
        if (n > 0)
            cursor -= root._gap;
        host.implicitWidth = Math.round(root.vertical ? cross : Math.max(cursor, 0));
        host.implicitHeight = Math.round(root.vertical ? Math.max(cursor, 0) : cross);
    }

    function indexAt(x: real, y: real): int {
        const n = pins.count;
        if (n === 0)
            return 0;
        const along = root.vertical ? y - host.y : x - host.x;
        for (let i = 0; i < n; i++) {
            const item = pins.itemAt(i);
            if (!item)
                continue;
            const mid = root.vertical ? item.y + item.height / 2 : item.x + item.width / 2;
            if (along < mid)
                return i;
        }
        return n;
    }

    function trashContains(x: real, y: real): bool {
        if (!trash.visible)
            return false;
        const slop = Tokens.spacing.sm;
        return x >= trash.x - slop && y >= trash.y - slop
            && x <= trash.x + trash.width + slop && y <= trash.y + trash.height + slop;
    }

    function _markAt(index: int): real {
        const n = pins.count;
        if (n === 0)
            return 0;
        if (index >= n) {
            const last = pins.itemAt(n - 1);
            if (!last)
                return 0;
            return root.vertical
                ? last.y + last.height + root._gap / 2
                : last.x + last.width + root._gap / 2;
        }
        const item = pins.itemAt(index);
        if (!item)
            return 0;
        return root.vertical ? item.y - root._gap / 2 : item.x - root._gap / 2;
    }

    Item {
        id: host
        x: root.vertical ? (root.width - host.implicitWidth) / 2 : root._lead
        y: root.vertical ? root._lead : (root.height - host.implicitHeight) / 2

        Repeater {
            id: pins
            model: root.ids.length
            onItemAdded: Qt.callLater(root.layout)
            onItemRemoved: Qt.callLater(root.layout)

            DockPin {
                appId: String(root.ids[index] || "")
                vertical: root.vertical
                edge: DockLayout.position
                repeater: pins
                onFocused: root.pinFocused()
                onImplicitWidthChanged: root.layout()
                onImplicitHeightChanged: root.layout()
            }
        }
    }

    Rectangle {
        visible: root._dropAt >= 0
        width: root.vertical ? DockLayout.iconSize : Tokens.spacing.xs
        height: root.vertical ? Tokens.spacing.xs : Math.max(host.implicitHeight, DockLayout.iconSize)
        radius: Tokens.radius.full
        color: Colors.color.primary
        x: root.vertical ? host.x : host.x + root._markAt(root._dropAt) - width / 2
        y: root.vertical ? host.y + root._markAt(root._dropAt) - height / 2 : host.y + (host.implicitHeight - height) / 2
        z: 2
    }

    Item {
        id: trash
        visible: root._trash
        // Over the trash: the drop would happen here.
        readonly property bool _aimed: Dock.dragActive && Dock.hoverKind === "trash"
            && (Dock.hoverScreen === root.screenName || Dock.hoverScreen.length === 0)
        // Smaller than an app icon: a tool, not an app.
        width: Math.round(DockLayout.iconSize * 0.75)
        height: width
        scale: trash._aimed && !root._blocked ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: Motion.shortMs; easing.type: Easing.OutCubic } }
        x: root.vertical ? (root.width - width) / 2 : 0
        y: root.vertical ? 0 : (root.height - height) / 2
        z: 3
        Accessible.role: Accessible.Button
        Accessible.name: I18n.t(Dock.dragFromGrid ? "launcher.uninstall.trash" : "settings.dock.trash")

        // The same glass circle as the all-apps button; it fills with the
        // error colour once a pin is held over it.
        Rectangle {
            anchors.fill: parent
            radius: Tokens.radius.full
            color: Colors.color.surface
            opacity: trash._aimed && !root._blocked ? 0 : Chrome.washOpacity
        }
        Rectangle {
            anchors.fill: parent
            radius: Tokens.radius.full
            color: trash._aimed && !root._blocked ? Colors.color.errorContainer : "transparent"
            border.color: root._blocked ? Colors.color.outlineVariant : Colors.color.error
            border.width: Tokens.stroke.hairline
            Behavior on color { ColorAnimation { duration: Motion.shortMs } }
        }

        MIcon {
            id: glyph
            anchors.centerIn: parent
            name: "user-trash"
            size: Math.round(trash.width * 0.5)
            color: root._blocked ? Colors.color.onSurfaceVariant
                : trash._aimed ? Colors.color.onErrorContainer : Colors.color.error
            opacity: root._blocked ? Tokens.dimmedOpacity : 1
            tint: true
        }

        // Only a pin being unpinned wiggles; an uninstall target holds still.
        SequentialAnimation {
            running: trash.visible && Dock.dragFromDock
            loops: Animation.Infinite
            onRunningChanged: {
                if (!running)
                    glyph.rotation = 0;
            }
            NumberAnimation {
                target: glyph
                property: "rotation"
                to: Tokens.spacing.sm
                duration: Motion.shortMs
                easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                target: glyph
                property: "rotation"
                to: -Tokens.spacing.sm
                duration: Motion.shortMs
                easing.type: Easing.InOutQuad
            }
        }
    }

    // Every app, like the launcher's grid button: opens the launcher with
    // its app grid (a second click closes it).
    Item {
        id: allApps
        visible: DockLayout.allApps
        // Smaller than an app icon: a tool, not an app.
        width: Math.round(DockLayout.iconSize * 0.75)
        height: width
        x: root.vertical ? (root.width - width) / 2 : host.x + host.implicitWidth + root._gap
        y: root.vertical ? host.y + host.implicitHeight + root._gap : (root.height - height) / 2
        z: 3

        Rectangle {
            anchors.fill: parent
            radius: Tokens.radius.full
            color: Colors.color.surface
            opacity: Chrome.washOpacity
        }

        MIconButton {
            anchors.fill: parent
            size: parent.width
            iconSize: Math.round(parent.width * 0.55)
            iconName: "view-app-grid-symbolic"
            key: "launcher.allApps"
            tip: false
            checked: Launcher.open
            onClicked: Launcher.open ? Launcher.hide() : Launcher.showApps()
        }
    }
}
