import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

// Commands the phone can run on this computer (KDE Connect "Run command"):
// a list with change and remove, and "Add command", which opens a dialog
// with ready-made commands grouped by topic and fields for your own.
ColumnLayout {
    id: root

    spacing: Tokens.spacing.md

    property int removing: -1

    // The dialogs cover the whole Settings window, not this page only.
    readonly property Item _host: root.Window.window ? root.Window.window.contentItem : root

    function save(name: string, command: string, index: int) {
        const list = PhoneConnect.commands.slice();
        if (index >= 0 && index < list.length)
            list[index] = Object.assign({}, list[index], { name: name, command: command });
        else
            list.push({ name: name, command: command });
        PhoneConnect.saveCommands(list);
    }

    function confirmRemove() {
        const list = PhoneConnect.commands.slice();
        if (root.removing >= 0 && root.removing < list.length)
            list.splice(root.removing, 1);
        remover.open = false;
        root.removing = -1;
        PhoneConnect.saveCommands(list);
    }

    MHint {
        visible: PhoneConnect.paired.length === 0
        key: "phone.commandsNeedPhone"
        Layout.fillWidth: true
    }

    Repeater {
        model: PhoneConnect.commands

        MCard {
            required property var modelData
            required property int index
            Layout.fillWidth: true
            level: 1
            padding: Tokens.spacing.sm
            implicitHeight: line.implicitHeight + padding * 2
            Accessible.role: Accessible.Grouping
            Accessible.name: modelData.name + ": " + modelData.command

            RowLayout {
                id: line
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Tokens.spacing.md
                MIcon {
                    name: "utilities-terminal-symbolic"
                    size: Tokens.icon.sm
                    color: Colors.color.onSurfaceVariant
                    Layout.leftMargin: Tokens.spacing.xs
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    MText {
                        value: modelData.name
                        styleName: "bodyMedium"
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    MText {
                        value: modelData.command
                        styleName: "bodySmall"
                        font.family: Typography.family.monospace
                        color: Colors.color.onSurfaceVariant
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
                MIconButton {
                    iconName: "document-edit-symbolic"
                    key: "phone.edit"
                    onClicked: editor.openEdit(index, modelData)
                }
                MIconButton {
                    iconName: "edit-delete-symbolic"
                    key: "phone.remove"
                    onClicked: {
                        root.removing = index;
                        remover.open = true;
                    }
                }
            }
        }
    }

    MText {
        visible: PhoneConnect.commands.length === 0
        key: "phone.commandsEmpty"
        styleName: "bodyMedium"
        color: Colors.color.onSurfaceVariant
        Layout.fillWidth: true
    }

    MButton {
        kind: "tonal"
        iconName: "list-add-symbolic"
        key: "phone.addCommand"
        onClicked: editor.openAdd()
    }

    CommandEditor {
        id: editor
        parent: root._host
        anchors.fill: parent
        onSaved: (name, command, index) => root.save(name, command, index)
    }

    MDialog {
        id: remover
        parent: root._host
        anchors.fill: parent
        titleKey: "phone.removeTitle"
        bodyKey: "phone.removeBody"
        bodyParams: ({ name: (PhoneConnect.commands[root.removing] || {}).name || "" })
        confirmKey: "phone.remove"
        cancelKey: "phone.cancel"
        destructive: true
        onConfirmed: root.confirmRemove()
        onCancelled: {
            remover.open = false;
            root.removing = -1;
        }
    }
}
