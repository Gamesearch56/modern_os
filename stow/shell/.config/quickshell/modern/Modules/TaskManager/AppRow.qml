import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services/taskmgrModel.js" as Model

// One app: icon and name, CPU, memory, disk, End. The roles come from
// AppsPage's ListModel. A shell window (Settings, Files) is part of the
// desktop process, so it shows no figures of its own.
Rectangle {
    id: root

    required property string rowId
    required property string title
    required property string icon
    required property string iconUrl
    required property bool background
    required property bool shared
    required property bool closable
    required property real cpu
    required property real mem
    required property real io
    property real numWidth: 0
    property real endWidth: 0
    signal endRequested(string id)

    readonly property string dash: "–"

    implicitHeight: line.implicitHeight + Tokens.spacing.sm * 2
    radius: Tokens.radius.small
    color: hover.hovered ? Colors.color.surfaceContainerHigh : Colors.color.surfaceContainer

    HoverHandler { id: hover }

    RowLayout {
        id: line
        anchors.fill: parent
        anchors.leftMargin: Tokens.spacing.md
        anchors.rightMargin: Tokens.spacing.xs
        spacing: Tokens.spacing.sm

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
                visible: root.background || root.shared
                key: root.shared ? "taskManager.apps.shared" : "taskManager.apps.background"
                styleName: "bodySmall"
                color: Colors.color.onSurfaceVariant
                Layout.fillWidth: true
            }
        }
        MText {
            Layout.preferredWidth: root.numWidth
            horizontalAlignment: Text.AlignRight
            value: root.shared ? root.dash : Model.percent(root.cpu)
            familyRole: "monospace"
        }
        MText {
            Layout.preferredWidth: root.numWidth
            horizontalAlignment: Text.AlignRight
            value: root.shared ? root.dash : Model.bytes(root.mem)
            familyRole: "monospace"
        }
        MText {
            Layout.preferredWidth: root.numWidth
            horizontalAlignment: Text.AlignRight
            value: root.shared ? root.dash : Model.rate(root.io)
            familyRole: "monospace"
        }
        Item {
            Layout.preferredWidth: root.endWidth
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
