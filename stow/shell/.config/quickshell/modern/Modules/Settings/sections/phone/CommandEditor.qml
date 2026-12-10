import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "presets.js" as Presets

// Add or change a command for the phone. Adding asks first: ready-made
// (by topic; one already in the list cannot be picked again) or your own
// name and command. Changing goes straight to the fields.
MDialog {
    id: root

    // -1: adding; otherwise the row being changed.
    property int editing: -1
    // Adding goes in steps: "choose" (ready-made or own), "preset", "custom".
    property string step: "choose"
    property string presetKey: ""
    property string draftName: ""
    property string draftCommand: ""

    signal saved(string name, string command, int index)

    function _has(command: string): bool {
        return PhoneConnect.commands.some(c => c.command === command);
    }

    function openAdd() {
        root.editing = -1;
        root.step = "choose";
        root.presetKey = "";
        root.draftName = "";
        root.draftCommand = "";
        root.open = true;
    }

    function openEdit(i: int, c: var) {
        root.editing = i;
        root.step = "custom";
        root.draftName = String(c.name || "");
        root.draftCommand = String(c.command || "");
        root.open = true;
    }

    function save() {
        const name = root.draftName.trim();
        const command = root.draftCommand.trim();
        if (!name.length || !command.length)
            return;
        root.open = false;
        root.saved(name, command, root.editing);
    }

    // Cancel on a later step goes back to the choice.
    function back() {
        if (root.editing < 0 && root.step !== "choose") {
            root.step = "choose";
            root.presetKey = "";
            root.draftName = "";
            root.draftCommand = "";
            return;
        }
        root.open = false;
    }

    wide: true
    titleKey: root.editing >= 0 ? "phone.editTitle" : "phone.addTitle"
    confirmKey: root.editing >= 0 ? "phone.saveCommand" : "phone.addCommand"
    cancelKey: root.editing < 0 && root.step !== "choose" ? "phone.back" : "phone.cancel"
    showConfirm: root.step !== "choose"
    confirmEnabled: root.draftName.trim().length > 0 && root.draftCommand.trim().length > 0
    onConfirmed: root.save()
    onCancelled: root.back()

    // Step 1: which kind.
    ColumnLayout {
        visible: root.step === "choose"
        Layout.fillWidth: true
        spacing: Tokens.spacing.sm

        Repeater {
            model: [
                { step: "preset", icon: "view-list-symbolic", key: "choosePreset" },
                { step: "custom", icon: "utilities-terminal-symbolic", key: "chooseCustom" }
            ]

            MCard {
                id: option
                required property var modelData
                Layout.fillWidth: true
                level: 1
                padding: Tokens.spacing.md
                implicitHeight: optRow.implicitHeight + padding * 2
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: I18n.t("phone." + modelData.key)
                Accessible.description: I18n.t("phone." + modelData.key + "Hint")
                Accessible.onPressAction: root.step = modelData.step
                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        root.step = option.modelData.step;
                        event.accepted = true;
                    }
                }

                RowLayout {
                    id: optRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: Tokens.spacing.md
                    MIcon {
                        name: option.modelData.icon
                        size: Tokens.icon.md
                        color: Colors.color.primary
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        MText {
                            key: "phone." + option.modelData.key
                            styleName: "titleSmall"
                            Layout.fillWidth: true
                        }
                        MHint {
                            key: "phone." + option.modelData.key + "Hint"
                            Layout.fillWidth: true
                        }
                    }
                    MIcon {
                        name: "go-next-symbolic"
                        size: Tokens.icon.sm
                        color: Colors.color.onSurfaceVariant
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onPressed: optRing.markPointer()
                    onClicked: root.step = option.modelData.step
                }
                MFocusRing {
                    id: optRing
                    radius: Tokens.radius.medium
                }
            }
        }
    }

    // Step 2a: ready-made, by topic. One already in the list is shown
    // but cannot be picked again.
    ColumnLayout {
        visible: root.step === "preset"
        Layout.fillWidth: true
        spacing: Tokens.spacing.md

        Repeater {
            model: Presets.groups
            ColumnLayout {
                required property string modelData
                Layout.fillWidth: true
                spacing: Tokens.spacing.xs
                MText {
                    key: "phone.group." + modelData
                    styleName: "labelMedium"
                    color: Colors.color.onSurfaceVariant
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.sm
                    Repeater {
                        model: Presets.inGroup(modelData)
                        MChip {
                            required property var modelData
                            readonly property bool used: root._has(modelData.command)
                            key: "phone.preset." + modelData.key
                            enabled: !used
                            checked: root.presetKey === modelData.key
                            onClicked: {
                                root.presetKey = modelData.key;
                                root.draftName = I18n.t("phone.preset." + modelData.key);
                                root.draftCommand = modelData.command;
                            }
                        }
                    }
                }
            }
        }
    }

    // Step 2b (and changing one): name and command.
    ColumnLayout {
        visible: root.step === "custom"
        Layout.fillWidth: true
        spacing: Tokens.spacing.md

        MField {
            labelKey: "phone.nameLabel"
            MTextField {
                text: root.draftName
                placeholderKey: "phone.namePlaceholder"
                onTextChanged: root.draftName = text
            }
        }
        MField {
            labelKey: "phone.commandLabel"
            hintKey: "phone.commandHint"
            MTextField {
                text: root.draftCommand
                placeholderKey: "phone.commandPlaceholder"
                onTextChanged: root.draftCommand = text
                onAccepted: root.save()
            }
        }
    }
}
