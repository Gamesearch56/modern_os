import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

// Column names; a click sorts by that column, a second click turns it round.
RowLayout {
    id: root

    property var cols: ({})

    // Same insets as AppRow, so each name sits above its column.
    spacing: Tokens.spacing.md

    component Head: MouseArea {
        id: head
        property string column: ""
        property string labelKey: ""
        property bool alignRight: true
        readonly property bool active: TaskManager.sortColumn === head.column
        implicitHeight: label.implicitHeight + Tokens.spacing.sm * 2
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        activeFocusOnTab: true
        Accessible.role: Accessible.ColumnHeader
        Accessible.name: I18n.t(head.labelKey)
        Accessible.description: head.active
            ? I18n.t(TaskManager.sortDescending ? "taskManager.a11y.sortedDown" : "taskManager.a11y.sortedUp")
            : I18n.t("taskManager.a11y.sortBy")
        Accessible.onPressAction: TaskManager.sortBy(head.column)
        onClicked: TaskManager.sortBy(head.column)
        Keys.onSpacePressed: TaskManager.sortBy(head.column)
        Keys.onReturnPressed: TaskManager.sortBy(head.column)

        Row {
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: head.alignRight ? parent.right : undefined
            anchors.left: head.alignRight ? undefined : parent.left
            layoutDirection: head.alignRight ? Qt.RightToLeft : Qt.LeftToRight
            spacing: Tokens.spacing.xs
            MText {
                id: label
                key: head.labelKey
                styleName: "labelLarge"
                width: Math.min(implicitWidth, head.width - Tokens.icon.sm - Tokens.spacing.xs)
                color: head.active || head.containsMouse || head.activeFocus ? Colors.color.primary : Colors.color.onSurfaceVariant
            }
            MIcon {
                visible: head.active
                anchors.verticalCenter: parent.verticalCenter
                name: TaskManager.sortDescending ? "go-down" : "go-up"
                size: Tokens.icon.sm
                color: Colors.color.primary
            }
        }
    }

    Head {
        Layout.fillWidth: true
        column: "name"
        labelKey: "taskManager.apps.name"
        alignRight: false
    }
    Head {
        Layout.preferredWidth: root.cols.cpu
        column: "cpu"
        labelKey: "taskManager.apps.cpu"
    }
    Head {
        Layout.preferredWidth: root.cols.gpu
        column: "gpu"
        labelKey: "taskManager.apps.gpu"
    }
    Head {
        Layout.preferredWidth: root.cols.mem
        column: "mem"
        labelKey: "taskManager.apps.mem"
    }
    Head {
        Layout.preferredWidth: root.cols.io
        column: "io"
        labelKey: "taskManager.apps.disk"
    }
    Item {
        Layout.preferredWidth: root.cols.end
    }
}
