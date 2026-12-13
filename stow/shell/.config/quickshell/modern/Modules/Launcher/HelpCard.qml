import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"

// The launcher's "?" card: what to type in front (monospace, like a key)
// and what it does, one search per row, under a short heading.
Item {
    id: root

    property var rows: []
    property bool shown: false
    readonly property alias hovered: hover.hovered

    implicitWidth: card.implicitWidth
    implicitHeight: card.implicitHeight
    width: implicitWidth
    height: implicitHeight
    visible: opacity > 0
    opacity: root.shown ? 1 : 0
    scale: root.shown ? 1 : Motion.overlayScale(false)
    transformOrigin: Item.TopRight

    Behavior on opacity {
        enabled: Motion.overlaysFade
        NumberAnimation {
            duration: Motion.shortMs
            easing.bezierCurve: Motion.easingStandard
        }
    }
    Behavior on scale {
        NumberAnimation {
            duration: Motion.shortMs
            easing.bezierCurve: Motion.easingEmphasizedDecelerate
        }
    }

    HoverHandler {
        id: hover
    }

    MCard {
        id: card
        anchors.fill: parent
        level: 2
        padding: Tokens.spacing.md
        borderWidth: Tokens.stroke.hairline
        borderColor: Colors.color.outlineVariant
        implicitWidth: col.implicitWidth + padding * 2
        implicitHeight: col.implicitHeight + padding * 2

        ColumnLayout {
            id: col
            spacing: Tokens.spacing.sm
            MText {
                key: "launcher.help.title"
                styleName: "titleSmall"
                color: Colors.color.onSurface
            }

            GridLayout {
                columns: 2
                columnSpacing: Tokens.spacing.md
                rowSpacing: Tokens.spacing.sm

                Repeater {
                    model: root.rows
                    delegate: MKeycap {
                        required property var modelData
                        required property int index
                        Layout.row: index
                        Layout.column: 0
                        value: modelData.code
                    }
                }
                Repeater {
                    model: root.rows
                    delegate: MText {
                        required property var modelData
                        required property int index
                        Layout.row: index
                        Layout.column: 1
                        value: modelData.text
                        styleName: "bodyMedium"
                        color: Colors.color.onSurfaceVariant
                    }
                }
            }
        }
    }
}
