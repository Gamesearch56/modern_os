import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"

// One fact: a label, its value, and an optional smaller line under the
// value (cores and clock, RAM speed, a disk's kind and size).
RowLayout {
    id: root

    property string labelKey: ""
    property string value: ""
    property string detail: ""

    visible: root.value.length > 0
    spacing: Tokens.spacing.md
    Layout.fillWidth: true

    MText {
        key: root.labelKey
        styleName: "bodyMedium"
        color: Colors.color.onSurfaceVariant
        Layout.preferredWidth: Tokens.spacing.xxl * 8
        Layout.alignment: Qt.AlignTop
        elide: Text.ElideRight
    }
    ColumnLayout {
        spacing: 0
        Layout.fillWidth: true
        MText {
            value: root.value
            styleName: "bodyMedium"
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            Layout.fillWidth: true
        }
        MText {
            visible: root.detail.length > 0
            value: root.detail
            styleName: "bodySmall"
            color: Colors.color.onSurfaceVariant
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            Layout.fillWidth: true
        }
    }
}
