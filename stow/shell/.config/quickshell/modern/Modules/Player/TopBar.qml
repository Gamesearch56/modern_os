import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Services"
import "../../Widgets"

// The floating strip over the video: what is playing, where it is in the
// list, edit marks, the details card, the full menu behind "more", and
// close.
Rectangle {
    id: root

    property var actions: null
    readonly property bool menuOpen: more.open

    implicitHeight: row.implicitHeight + Tokens.spacing.sm * 2
    radius: Tokens.radius.full
    color: Colors.color.surfaceContainer
    border.color: Colors.color.outlineVariant
    border.width: Tokens.stroke.hairline

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.leftMargin: Tokens.spacing.lg
        anchors.rightMargin: Tokens.spacing.sm
        spacing: Tokens.spacing.xs

        MText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            value: PlayerDoc.empty ? I18n.t("player.launcherName") : PlayerDoc.name
            styleName: "titleSmall"
            elide: Text.ElideMiddle
        }

        MText {
            visible: PlayerDoc.count > 1
            Layout.rightMargin: Tokens.spacing.sm
            key: "player.position"
            params: ({ index: PlayerDoc.index + 1, count: PlayerDoc.count })
            styleName: "labelLarge"
            color: Colors.color.onSurfaceVariant
        }

        // Same place as in the Imageviewer: edit, then the details card.
        MIconButton {
            visible: !PlayerDoc.empty && !PlayerEdit.active && !!root.actions && root.actions.enabled("edit")
            readonly property var _edit: root.actions ? root.actions.def("edit") : null
            iconName: _edit ? _edit.icon : ""
            key: _edit ? _edit.key : ""
            tip: true
            onClicked: root.actions.run("edit")
        }

        MIconButton {
            visible: !PlayerDoc.empty
            readonly property var _info: root.actions ? root.actions.def("info") : null
            iconName: _info ? _info.icon : ""
            key: _info ? _info.key : ""
            tip: true
            enabled: !!root.actions && root.actions.enabled("info")
            checked: !!root.actions && root.actions.checked("info")
            onClicked: root.actions.run("info")
        }

        MIconButton {
            iconName: "view-more"
            key: "player.more"
            tip: true
            highlighted: more.open
            onClicked: more.open = !more.open

            MActionMenu {
                id: more
                stayOpen: true
                actions: root.actions
                items: root.actions ? root.actions.menuItems() : []
            }
        }

        MIconButton {
            iconName: "window-close"
            key: "player.actions.close"
            close: true
            tip: true
            onClicked: root.actions.run("close")
        }
    }
}
