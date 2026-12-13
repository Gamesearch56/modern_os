// Settings form brick: label, default-slot control, optional hint.
import QtQuick
import QtQuick.Layouts
import "../Commons"

ColumnLayout {
    id: root

    property string labelKey: ""
    property string hintKey: ""
    property string hintValue: ""
    // A question mark at the end of the label row; hovering it shows this.
    property string helpKey: ""
    property alias labelExtra: labelSlot.data
    property alias headerExtra: headerSlot.data
    property int _labelExtras: 0

    default property alias extra: controlSlot.data

    spacing: Tokens.spacing.xs
    Layout.fillWidth: true
    clip: false

    RowLayout {
        visible: root.labelKey.length > 0 || root._labelExtras > 0 || headerSlot.children.length > 0 || root.helpKey.length > 0
        Layout.fillWidth: true
        spacing: Tokens.spacing.sm

        MText {
            visible: root.labelKey.length > 0
            key: root.labelKey
            styleName: "titleSmall"
            Layout.fillWidth: root._labelExtras === 0
        }

        // Sits against the label. headerExtra stays at the far end.
        Row {
            id: labelSlot
            spacing: Tokens.spacing.xs
            Layout.alignment: Qt.AlignVCenter
            visible: root._labelExtras > 0
            onChildrenChanged: root._labelExtras = children.length
            Component.onCompleted: root._labelExtras = children.length
        }

        Item {
            Layout.fillWidth: root._labelExtras > 0
            visible: root._labelExtras > 0
        }

        Row {
            id: headerSlot
            spacing: Tokens.spacing.xs
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
        }

        // A round question mark; hovering it opens the note.
        Rectangle {
            id: help
            visible: root.helpKey.length > 0
            implicitWidth: Tokens.icon.xs + Tokens.spacing.xxs
            implicitHeight: Tokens.icon.xs + Tokens.spacing.xxs
            radius: Tokens.radius.full
            color: helpHover.hovered ? Colors.color.secondaryContainer : "transparent"
            border.width: Tokens.stroke.focus * 3 / 4
            border.color: helpHover.hovered ? Colors.color.primary : Colors.color.outline
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            Accessible.role: Accessible.StaticText
            Accessible.name: root.helpKey.length ? I18n.t(root.helpKey) : ""

            MText {
                anchors.centerIn: parent
                value: "?"
                styleName: "labelMedium"
                font.bold: true
                color: helpHover.hovered ? Colors.color.onSecondaryContainer : Colors.color.onSurfaceVariant
            }

            HoverHandler {
                id: helpHover
                cursorShape: Qt.WhatsThisCursor
            }

            MTooltip {
                open: helpHover.hovered
                key: root.helpKey
                anchor: help
                wrap: true
                markdown: true
                maxWidth: Tokens.spacing.xxl * 11
            }
        }
    }

    Item {
        id: controlSlot
        Layout.fillWidth: true
        implicitHeight: children.length > 0 ? children[0].implicitHeight : 0
        implicitWidth: Tokens.spacing.xxl * 8

        onChildrenChanged: {
            if (children.length > 0) {
                children[0].anchors.left = controlSlot.left;
                children[0].anchors.right = controlSlot.right;
            }
        }
    }

    MHint {
        visible: root.hintKey.length > 0 || root.hintValue.length > 0
        key: root.hintKey
        value: root.hintValue
        Layout.fillWidth: true
    }
}
