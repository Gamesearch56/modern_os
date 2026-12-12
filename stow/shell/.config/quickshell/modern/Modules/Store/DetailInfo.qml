import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"

ColumnLayout {
    id: root

    property var info: ({})
    // A web app has an address instead of version, size and license.
    readonly property bool web: String(root.info && root.info.repo || "") === "web"

    spacing: Tokens.spacing.sm
    Layout.fillWidth: true

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: Tokens.spacing.md
        rowSpacing: Tokens.spacing.xs

        MText {
            visible: root.web
            key: "store.address"
            styleName: "labelLarge"
            color: Colors.color.onSurfaceVariant
        }
        MText {
            visible: root.web
            value: String(root.info.url || "")
            styleName: "bodyMedium"
            wrapMode: Text.WrapAnywhere
            Layout.fillWidth: true
        }
        MText {
            visible: !root.web
            key: "store.version"
            styleName: "labelLarge"
            color: Colors.color.onSurfaceVariant
        }
        MText {
            visible: !root.web
            value: String(root.info.version || "")
            styleName: "bodyMedium"
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
        MText {
            visible: !root.web
            key: "store.size"
            styleName: "labelLarge"
            color: Colors.color.onSurfaceVariant
        }
        MText {
            visible: !root.web
            value: String(root.info.isize || "")
            styleName: "bodyMedium"
            Layout.fillWidth: true
        }
        MText {
            visible: !root.web
            key: "store.license"
            styleName: "labelLarge"
            color: Colors.color.onSurfaceVariant
        }
        MText {
            visible: !root.web
            value: String(root.info.licenses || "")
            styleName: "bodyMedium"
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }
}
