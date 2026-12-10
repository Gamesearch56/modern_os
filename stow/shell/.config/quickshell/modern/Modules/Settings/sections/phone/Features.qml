import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

// What one paired phone may do with this computer, in plain words. Each
// switch turns a KDE Connect plugin on or off for that phone.
ColumnLayout {
    id: root

    property var device: null

    spacing: Tokens.spacing.lg

    readonly property var rows: [
        { plugin: "kdeconnect_clipboard", key: "clipboard" },
        { plugin: "kdeconnect_notifications", key: "notifications" },
        { plugin: "kdeconnect_mpriscontrol", key: "media" },
        { plugin: "kdeconnect_share", key: "share" },
        { plugin: "kdeconnect_runcommand", key: "runCommands" },
        { plugin: "kdeconnect_findmyphone", key: "find" },
        { plugin: "kdeconnect_battery", key: "battery" },
        { plugin: "kdeconnect_sftp", key: "files" }
    ]

    Repeater {
        model: root.rows

        RowLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: Tokens.spacing.md
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                MText {
                    key: "phone.feature." + modelData.key
                    styleName: "bodyMedium"
                    Layout.fillWidth: true
                }
                MHint {
                    key: "phone.feature." + modelData.key + "Hint"
                    Layout.fillWidth: true
                }
            }
            MSwitch {
                checked: !!(root.device && root.device.plugins && root.device.plugins[modelData.plugin])
                onToggled: (v) => PhoneConnect.setPlugin(root.device.id, modelData.plugin, v)
            }
        }
    }
}
