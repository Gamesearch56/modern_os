import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"

// One fact in the Properties dialog: its name on the left, the value on
// the right. The value can be selected and copied (a path, a size).
RowLayout {
    id: root

    property string labelKey: ""
    property string value: ""

    Layout.fillWidth: true
    spacing: Tokens.spacing.md
    visible: root.value.length > 0

    MText {
        Layout.preferredWidth: Tokens.spacing.xxl * 4
        Layout.alignment: Qt.AlignTop
        key: root.labelKey
        styleName: "bodyMedium"
        color: Colors.color.onSurfaceVariant
        elide: Text.ElideRight
    }

    TextEdit {
        Layout.fillWidth: true
        text: root.value
        readOnly: true
        selectByMouse: true
        wrapMode: TextEdit.WrapAnywhere
        color: Colors.color.onSurface
        selectionColor: Colors.color.primaryContainer
        selectedTextColor: Colors.color.onPrimaryContainer
        font.family: Typography.family.ui
        font.pixelSize: Typography.style("bodyMedium").pixelSize
    }
}
