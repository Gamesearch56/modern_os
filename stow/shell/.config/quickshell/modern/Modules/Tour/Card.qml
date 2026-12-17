import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

// One tour step: where we are, what this part does, the keys for it, and
// Back / Next. Next walks the step's parts (dots) before the next step.
// Enter or Right goes on, Left goes back; Esc does nothing.
MPanelSurface {
    id: root

    readonly property var step: Tour.step
    readonly property bool last: Tour.index >= Tour.count - 1 && Tour.part >= Tour.parts.length - 1
    // keybinds.* combos as the user set them; fileManager has its own key.
    function _styled(t) {
        const esc = String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/\n/g, "<br>");
        return esc.replace(/\uF17A/g, '<font face="' + Typography.family.monospace + '">\uF17A</font>');
    }
    readonly property var combos: (root.step.caps || []).concat((root.step.keys || []).map(k => String((Config.keybinds || {})[k] || "")))
        .filter(c => c.length > 0)

    implicitHeight: col.implicitHeight + Tokens.spacing.lg * 2

    Accessible.role: Accessible.Dialog
    Accessible.name: I18n.t("tour." + root.step.id + ".title")
    Accessible.description: I18n.t(Tour.bodyKey, { minutes: Tour.minutes })

    // Esc does not end the tour (an Esc meant for an open panel or a
    // stray key would throw it away); "End tour" does.
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Right)
            Tour.next();
        else if (event.key === Qt.Key_Left)
            Tour.back();
        else
            return;
        event.accepted = true;
    }

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.spacing.lg
        spacing: Tokens.spacing.md

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.md
            MIcon {
                name: String(root.step.icon || "start-here")
                size: Tokens.icon.lg
                tint: false
                preferSymbolic: false
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                MText {
                    key: "tour.progress"
                    params: ({ n: Tour.index + 1, count: Tour.count })
                    styleName: "labelMedium"
                    color: Colors.color.primary
                }
                MText {
                    key: "tour." + root.step.id + ".title"
                    styleName: "titleLarge"
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }

        // Styled so the Windows logo (Nerd Font, U+F17A) gets a font
        // that has it; Inter has no such glyph and shows an empty box.
        MText {
            text: root._styled(I18n.t(Tour.bodyKey, { minutes: Tour.minutes }))
            textFormat: Text.StyledText
            styleName: "bodyMedium"
            color: Colors.color.onSurfaceVariant
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Flow {
            visible: root.combos.length > 0
            Layout.fillWidth: true
            spacing: Tokens.spacing.sm
            Repeater {
                model: root.combos
                MKeycap {
                    required property string modelData
                    value: modelData
                }
            }
        }

        // The parts of this step: one dot each, the current one long.
        Row {
            visible: Tour.parts.length > 1
            spacing: Tokens.spacing.xs
            Repeater {
                model: Tour.parts.length
                Rectangle {
                    required property int index
                    width: index === Tour.part ? Tokens.spacing.lg : Tokens.spacing.sm
                    height: Tokens.spacing.sm
                    radius: height / 2
                    color: index <= Tour.part ? Colors.color.primary : Colors.color.outlineVariant
                    Behavior on width { NumberAnimation { duration: Motion.shortMs } }
                }
            }
        }

        MLinearProgress {
            Layout.fillWidth: true
            value: (Tour.index + 1) / Math.max(1, Tour.count)
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.sm
            MButton {
                kind: "text"
                key: "tour.end"
                onClicked: Tour.end()
            }
            Item {
                Layout.fillWidth: true
            }
            MButton {
                visible: Tour.index > 0 || Tour.part > 0
                kind: "text"
                key: "tour.back"
                onClicked: Tour.back()
            }
            MButton {
                kind: "filled"
                key: root.last ? "tour.finish" : (Tour.index === 0 ? "tour.begin" : "tour.next")
                onClicked: Tour.next()
            }
        }
    }
}
