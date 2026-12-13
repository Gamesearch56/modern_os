import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"

// One part's live card: its name and headline value with a bar, then
// label/value rows (clock, temperature, memory, rates).
Rectangle {
    id: root

    property string titleKey: ""
    property string valueText: ""
    property real percent: 0
    property bool showTrack: true
    // [{ key: "settings.overview.live.clock", value: "3.13 GHz" }, …]
    // A row with `label` instead of `key` shows that text; `heading: true`
    // starts a sub-group (one disk) and needs no value.
    property var rows: []

    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.preferredWidth: 1
    Layout.minimumHeight: root.implicitHeight
    implicitHeight: col.implicitHeight + Tokens.spacing.md * 2
    radius: Tokens.radius.small
    color: Colors.color.surfaceContainer

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.spacing.md
        spacing: Tokens.spacing.sm

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.xs
            MText {
                key: root.titleKey
                styleName: "titleSmall"
                Layout.fillWidth: true
            }
            MText {
                value: root.valueText
                styleName: "labelLarge"
                familyRole: "monospace"
            }
        }

        Rectangle {
            visible: root.showTrack
            Layout.fillWidth: true
            Layout.preferredHeight: Tokens.spacing.xs
            radius: Tokens.radius.full
            color: Colors.color.outlineVariant
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, root.percent / 100))
                height: parent.height
                radius: parent.radius
                color: Colors.color.primary
            }
        }

        Repeater {
            model: root.rows.filter(r => r && (r.heading || String(r.value || "").length))
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: Tokens.spacing.xs
                Layout.topMargin: modelData.heading ? Tokens.spacing.xs : 0
                MText {
                    key: modelData.key || ""
                    value: modelData.label || ""
                    styleName: modelData.heading ? "labelLarge" : "bodyMedium"
                    color: modelData.heading ? Colors.color.onSurface : Colors.color.onSurfaceVariant
                    Layout.fillWidth: true
                }
                MText {
                    visible: !modelData.heading
                    value: modelData.value || ""
                    styleName: "bodyMedium"
                    familyRole: "monospace"
                }
            }
        }
    }
}
