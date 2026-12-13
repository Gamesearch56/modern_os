import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services/taskmgrModel.js" as Model

// One app: icon, name and a line about it, then CPU, GPU, memory, disk
// and End in the columns AppsHeader names. The roles come from
// AppsPage's ListModel. `dashes` is a row without figures of its own (a
// shell window, or a web app inside its browser's processes). GPU shows
// "–" where the driver does not report use per process (gpuKnown false).
Rectangle {
    id: root

    required property string rowId
    required property string title
    required property string subtitle
    required property string icon
    required property string iconUrl
    required property bool dashes
    required property bool closable
    required property real cpu
    required property real gpu
    required property real mem
    required property real io
    property var cols: ({})
    property bool gpuKnown: false
    signal endRequested(string id)
    // Up/Down walk the rows (AppsPage moves the focus).
    signal moveRequested(int delta)

    readonly property string _dash: I18n.t("taskManager.a11y.none")

    // Keyboard: Tab reaches the list, arrows walk it, Delete ends the
    // app (after the same confirm step as the × button).
    activeFocusOnTab: true
    border.width: root.activeFocus ? Tokens.stroke.focus : 0
    border.color: Colors.color.primary
    Accessible.role: Accessible.ListItem
    Accessible.name: I18n.t("taskManager.a11y.row", {
        name: root.title,
        cpu: root.dashes ? root._dash : Model.percent(root.cpu),
        gpu: root.dashes || !root.gpuKnown ? root._dash : Model.percent(root.gpu),
        mem: root.dashes ? root._dash : Model.bytes(root.mem),
        io: root.dashes ? root._dash : Model.rate(root.io)
    })
    Accessible.description: [root.subtitle, root.closable ? I18n.t("taskManager.a11y.endHint") : ""]
        .filter(t => t.length).join(". ")
    Keys.onPressed: (event) => {
        if ((event.key === Qt.Key_Delete) && root.closable) {
            root.endRequested(root.rowId);
            event.accepted = true;
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
            root.moveRequested(event.key === Qt.Key_Down ? 1 : -1);
            event.accepted = true;
        }
    }

    implicitHeight: Math.max(line.implicitHeight + Tokens.spacing.sm * 2, Tokens.spacing.xxl * 1.75)
    radius: Tokens.radius.small
    color: hover.hovered ? Colors.color.surfaceContainerHigh : Colors.color.surfaceContainer

    HoverHandler { id: hover }

    component Figure: MText {
        property bool idle: false
        horizontalAlignment: Text.AlignRight
        familyRole: "monospace"
        styleName: "bodyMedium"
        color: root.dashes || idle ? Colors.color.onSurfaceVariant : Colors.color.onSurface
    }

    RowLayout {
        id: line
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Tokens.spacing.md
        anchors.rightMargin: Tokens.spacing.xs
        spacing: Tokens.spacing.md

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.md

            MIcon {
                name: root.iconUrl.length ? "" : (root.icon || "application-x-executable")
                source: root.iconUrl
                size: Tokens.icon.md
                tint: false
                preferSymbolic: false
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                MText {
                    value: root.title
                    styleName: "bodyLarge"
                    Layout.fillWidth: true
                }
                MText {
                    visible: root.subtitle.length > 0
                    value: root.subtitle
                    styleName: "bodySmall"
                    color: Colors.color.onSurfaceVariant
                    Layout.fillWidth: true
                }
            }
        }
        Figure {
            Layout.preferredWidth: root.cols.cpu
            value: root.dashes ? "–" : Model.percent(root.cpu)
            idle: root.cpu < 0.05
        }
        Figure {
            Layout.preferredWidth: root.cols.gpu
            value: root.dashes || !root.gpuKnown ? "\u2013" : Model.percent(root.gpu)
            idle: !root.gpuKnown || root.gpu < 0.05
        }
        Figure {
            Layout.preferredWidth: root.cols.mem
            value: root.dashes ? "–" : Model.bytes(root.mem)
            idle: root.mem <= 0
        }
        Figure {
            Layout.preferredWidth: root.cols.io
            value: root.dashes ? "–" : Model.rate(root.io)
            idle: root.io <= 0
        }
        Item {
            Layout.preferredWidth: root.cols.end
            implicitHeight: endBtn.implicitHeight
            MIconButton {
                id: endBtn
                tabFocus: false
                anchors.centerIn: parent
                visible: root.closable
                close: true
                iconName: "window-close"
                key: "taskManager.apps.end"
                tip: true
                tipEdge: "left"
                size: Tokens.spacing.xl
                iconSize: Tokens.icon.sm
                onClicked: root.endRequested(root.rowId)
            }
        }
    }
}
