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
