import QtQuick
import "../../Commons"
import "../../Widgets"
import "../../Services"

Item {
    id: root

    clip: true
    // A long path used to paint past the window. The row is wider than
    // the bar; the scroller moves it instead of growing the window.
    property bool _pin: true

    function _showTail() {
        scroller.contentX = Math.max(0, scroller.contentWidth - scroller.width);
    }

    MTextField {
        id: location
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: Files.locationOpen
        text: Files.path
        placeholderKey: "files.toolbar.location"
        onAccepted: {
            Files.locationOpen = false;
            Files.show(location.text);
        }
        onEscaped: Files.locationOpen = false
        onActiveFocusChanged: Files.typing = focused
        onVisibleChanged: if (visible) forceActiveFocus()
    }

    // The plain wheel scrolls a long path sideways (Alt was needed). It
    // sits above the crumbs but takes no buttons, so clicks go through.
    MouseArea {
        anchors.fill: scroller
        z: 1
        visible: scroller.visible && scroller.interactive
        acceptedButtons: Qt.NoButton
        onWheel: (wheel) => {
            const step = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x;
            const end = Math.max(0, scroller.contentWidth - scroller.width);
            scroller.contentX = Math.max(0, Math.min(end, scroller.contentX - step));
        }
    }

    Flickable {
        id: scroller
        anchors.fill: parent
        visible: !Files.locationOpen
        clip: true
        contentHeight: height
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.HorizontalFlick
        interactive: contentWidth > width

        // Row.implicitWidth stays at the bar width here, so the tail is
        // drawn outside the window and there is nothing to scroll.
        contentWidth: {
            const kids = trail.children;
            let span = 0;
            let count = 0;
            for (let i = 0; i < kids.length; i++) {
                const w = kids[i].width;
                if (w <= 0)
                    continue;
                span += w;
                count++;
            }
            if (count > 1)
                span += trail.spacing * (count - 1);
            return span;
        }
        onMovementStarted: root._pin = false
        onContentWidthChanged: if (root._pin) Qt.callLater(root._showTail)

        Row {
            id: trail
            height: scroller.height
            spacing: Tokens.spacing.sm

            Repeater {
                model: root._crumbs
                delegate: Row {
                    id: segment
                    required property var modelData
                    required property int index
                    height: trail.height
                    spacing: Tokens.spacing.sm

                    MIcon {
                        visible: segment.index > 0
                        anchors.verticalCenter: parent.verticalCenter
                        name: "go-next"
                        size: Tokens.icon.xs
                        color: Colors.color.onSurfaceVariant
                    }

                    Item {
                        id: crumb
                        width: label.implicitWidth + (modelData.root ? Tokens.icon.xs + Tokens.spacing.xs : 0) + Tokens.spacing.sm * 2
                        height: parent.height

                        HoverHandler {
                            id: hover
                            cursorShape: segment.index === root._crumbs.length - 1 ? Qt.ArrowCursor : Qt.PointingHandCursor
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Tokens.radius.full
                            color: Colors.color.onSurface
                            opacity: {
                                if (FilesDrag.active && FilesDrag.drop === String(segment.modelData.path || ""))
                                    return Tokens.interaction.focus;
                                if (segment.index === root._crumbs.length - 1)
                                    return Tokens.interaction.focus;
                                if (hover.hovered)
                                    return Tokens.interaction.hover;
                                return 0;
                            }
                            border.width: FilesDrag.active && FilesDrag.drop === String(segment.modelData.path || "") ? Tokens.stroke.focus : 0
                            border.color: Colors.color.primary
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: Tokens.spacing.xs
                            MIcon {
                                visible: modelData.root
                                anchors.verticalCenter: parent.verticalCenter
                                name: "drive-harddisk"
                                size: Tokens.icon.xs
                                color: Colors.color.onSurface
                            }
                            MText {
                                id: label
                                anchors.verticalCenter: parent.verticalCenter
                                key: modelData.key
                                value: modelData.label
                                styleName: "bodyMedium"
                                color: segment.index === root._crumbs.length - 1 ? Colors.color.onSurface : Colors.color.onSurfaceVariant
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: segment.index === root._crumbs.length - 1 ? Qt.ArrowCursor : Qt.PointingHandCursor
                            focus: true
                            // The crumb would otherwise keep the wheel, so a
                            // long path cannot be scrolled.
                            onWheel: (wheel) => { wheel.accepted = false; }
                            onPressed: forceActiveFocus()
                            onClicked: {
                                if (segment.index === root._crumbs.length - 1)
                                    return;
                                if (Files.place === "network") {
                                    FilesNet.server = "";
                                    return;
                                }
                                const dest = String(segment.modelData.path || "");
                                const child = root._child(dest);
                                Files.go(dest, true, child.length ? [child] : []);
                            }
                        }

                        DropArea {
                            anchors.fill: parent
                            enabled: String(segment.modelData.path || "").charAt(0) === "/"
                            keys: ["text/uri-list"]
                            onEntered: (drag) => {
                                FilesDrag.offer(drag);
                                FilesDrag.cover();
                                FilesDrag.drop = String(segment.modelData.path || "");
                            }
                            onExited: {
                                if (FilesDrag.drop === String(segment.modelData.path || ""))
                                    FilesDrag.drop = "";
                                FilesDrag.uncover();
                            }
                            onDropped: (drag) => {
                                const dest = String(segment.modelData.path || "");
                                FilesDrag.offer(drag);
                                if (!FilesDrag.active || dest.charAt(0) !== "/")
                                    return;
                                FilesDrag.drop = dest;
                                drag.accept(Qt.MoveAction);
                                FilesDrag.land();
                            }
                        }
                    }
                }
            }
        }
    }

    Connections {
        target: Files
        function onPathChanged() {
            root._pin = true;
            Qt.callLater(root._showTail);
        }
    }

    readonly property bool _shown: !FilesSearch.active && (Files.place !== "recent" || Files.locationOpen)

    readonly property var _crumbs: {
        if (FilesSearch.active || Files.place === "recent")
            return [];
        if (Files.place === "favorites")
            return [{ key: "files.places.favorites", label: "", path: "", root: false }];
        if (Files.place === "network") {
            const rows = [{ key: "files.places.network", label: "", path: "", root: false }];
            const host = String(FilesNet.server || "").replace(/^smb:\/\//, "");
            if (host.length)
                rows.push({ key: "", label: host, path: "", root: false });
            return rows;
        }
        const path = Files.path || "/";
        // A phone (KDE Connect mount): its name, not /run/user/1000/<id>/storage/emulated/0
        // (0 is Android's first user).
        const at = path.match(/^\/run\/user\/\d+\/([^/]+)(?:\/storage\/emulated\/\d+)?/);
        const phone = at ? PhoneConnect.devices.find(d => d.id === at[1]) : null;
        const base = phone ? at[0] : "";
        const parts = path.slice(base.length).split("/").filter(part => part.length > 0);
        const rows = [phone ? { key: "", label: String(phone.name || ""), path: base, root: false }
                            : { key: "files.path.root", label: "", path: "/", root: true }];
        let acc = base;
        for (let i = 0; i < parts.length; i++) {
            acc += "/" + parts[i];
            rows.push({ key: "", label: parts[i], path: acc, root: false });
        }
        return rows;
    }

    function _child(dest: string): string {
        if (Files.place !== "folder")
            return "";
        const current = String(Files.path || "");
        if (current.charAt(0) !== "/" || dest.charAt(0) !== "/")
            return "";
        if (dest === "/") {
            const leaf = current.split("/").filter(part => part.length > 0)[0] || "";
            return leaf.length ? "/" + leaf : "";
        }
        const prefix = dest + "/";
        if (current.indexOf(prefix) !== 0)
            return "";
        const leaf = current.slice(prefix.length).split("/")[0];
        return leaf.length ? prefix + leaf : "";
    }
}
