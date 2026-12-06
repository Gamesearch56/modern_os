import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

// How full a drive is: a bar (used in the primary color, the rest free)
// and "x used · y free of z" under it, with the drive's name above.
ColumnLayout {
    id: root

    property string titleKey: ""
    property var titleParams: ({})
    property real used: 0
    property real free: 0
    property real total: 0

    readonly property real _total: root.total > 0 ? root.total : root.used + root.free

    Layout.fillWidth: true
    spacing: Tokens.spacing.xs
    visible: root._total > 0

    MText {
        Layout.fillWidth: true
        key: root.titleKey
        params: root.titleParams
        styleName: "titleSmall"
        elide: Text.ElideMiddle
    }

    MStackedBar {
        Layout.fillWidth: true
        segments: [
            { id: "used", frac: root._total > 0 ? root.used / root._total : 0, color: Colors.color.primary },
            { id: "free", frac: root._total > 0 ? root.free / root._total : 0, color: Colors.color.surfaceContainerHighest }
        ]
    }

    MText {
        Layout.fillWidth: true
        key: "files.properties.usage"
        params: ({ used: Storage.formatBytes(root.used), free: Storage.formatBytes(root.free), total: Storage.formatBytes(root._total) })
        styleName: "bodySmall"
        color: Colors.color.onSurfaceVariant
    }
}
