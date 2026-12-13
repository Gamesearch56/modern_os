import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"

// The chosen part: its name and model, the minute-long graph, what the
// lines mean, and every figure for it.
ColumnLayout {
    id: root

    property var cat: ({})

    spacing: Tokens.spacing.md

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.md
        MText {
            key: String(root.cat.titleKey || "")
            styleName: "headlineSmall"
        }
        MText {
            value: String(root.cat.name || "")
            styleName: "bodyMedium"
            color: Colors.color.onSurfaceVariant
            horizontalAlignment: Text.AlignRight
            Layout.fillWidth: true
        }
    }

    MLineChart {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: Tokens.spacing.xxl * 5
        values: root.cat.hist || []
        values2: root.cat.hist2 || []
        maxValue: Number(root.cat.max) || 0
        gridLines: 3
        description: I18n.t("taskManager.a11y.chart", {
            name: I18n.t(String(root.cat.titleKey || "")), value: String(root.cat.value || "")
        })
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.lg
        MText {
            key: "taskManager.perf.minute"
            styleName: "labelSmall"
            color: Colors.color.onSurfaceVariant
            Layout.fillWidth: true
        }
        Repeater {
            model: root.cat.legend || []
            RowLayout {
                required property var modelData
                required property int index
                spacing: Tokens.spacing.xs
                Rectangle {
                    implicitWidth: Tokens.spacing.md
                    implicitHeight: Tokens.stroke.focus * 2
                    radius: height / 2
                    color: index === 0 ? Colors.color.primary : Colors.color.tertiary
                }
                MText {
                    key: modelData
                    styleName: "labelSmall"
                    color: Colors.color.onSurfaceVariant
                }
            }
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 3
        columnSpacing: Tokens.spacing.sm
        rowSpacing: Tokens.spacing.sm

        Repeater {
            model: root.cat.stats || []
            Rectangle {
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: cell.implicitHeight + Tokens.spacing.sm * 2
                radius: Tokens.radius.small
                color: Colors.color.surfaceContainer
                Accessible.role: Accessible.StaticText
                Accessible.name: I18n.t(modelData.key) + ": " + String(modelData.value)

                ColumnLayout {
                    id: cell
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Tokens.spacing.md
                    anchors.rightMargin: Tokens.spacing.md
                    spacing: 0
                    MText {
                        key: modelData.key
                        styleName: "labelMedium"
                        color: Colors.color.onSurfaceVariant
                        Layout.fillWidth: true
                    }
                    MText {
                        value: String(modelData.value)
                        styleName: "titleMedium"
                        familyRole: "monospace"
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }
}
