import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "../../"

// The phone menu: name and battery, and the everyday feature switches.
// The header holds open files, ring (asks first: it is loud) and the gear
// for Settings → Smartphone.
Item {
    id: root

    property var phone: null
    signal closeMenu()

    width: parent ? parent.width : Tokens.spacing.xxl * 12
    implicitHeight: chrome.implicitHeight

    readonly property var _plugins: (root.phone && root.phone.plugins) || ({})
    readonly property bool _battery: !!root.phone && root.phone.battery !== undefined && !!root._plugins.kdeconnect_battery
        && PhoneConnect.supports(root.phone, "kdeconnect_battery")

    BarPanelChrome {
        id: chrome
        width: root.width
        titleKey: "bar.phone"

        actions: [
            MIconButton {
                visible: !!root._plugins.kdeconnect_sftp && PhoneConnect.supports(root.phone, "kdeconnect_sftp")
                iconName: "folder-symbolic"
                key: "phone.browse"
                tip: true
                onClicked: {
                    root.closeMenu();
                    PhoneConnect.browse(root.phone.id);
                }
            },
            MIconButton {
                visible: !!root._plugins.kdeconnect_findmyphone && PhoneConnect.supports(root.phone, "kdeconnect_findmyphone")
                iconName: "audio-volume-high-symbolic"
                key: "phone.ring"
                tip: true
                onClicked: ringAsk.open = true
            },
            MIconButton {
                iconName: "emblem-system-symbolic"
                key: "phone.openSettings"
                tip: true
                onClicked: {
                    root.closeMenu();
                    Settings.openAt("phone", "");
                }
            }
        ]

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.md
            MIcon {
                name: "smartphone"
                size: Tokens.icon.lg
                tint: false
                preferSymbolic: false
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                MText {
                    value: root.phone ? String(root.phone.name || "") : ""
                    styleName: "titleMedium"
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                MText {
                    value: !root.phone ? ""
                        : root._battery
                            ? I18n.t(root.phone.charging ? "phone.statusCharging" : "phone.statusBattery", { percent: root.phone.battery })
                            : I18n.t("phone.statusConnected")
                    styleName: "bodySmall"
                    color: Colors.color.primary
                    Layout.fillWidth: true
                }
            }
        }

        MLinearProgress {
            visible: root._battery
            Layout.fillWidth: true
            value: root._battery ? root.phone.battery / 100 : 0
        }

        // Everyday switches; the rest are in Settings.
        Repeater {
            // Only what this phone can do.
            model: [
                { plugin: "kdeconnect_clipboard", key: "clipboard" },
                { plugin: "kdeconnect_notifications", key: "notifications" },
                { plugin: "kdeconnect_mpriscontrol", key: "media" },
                { plugin: "kdeconnect_runcommand", key: "runCommands" }
            ].filter(r => PhoneConnect.supports(root.phone, r.plugin))
            MListItem {
                required property var modelData
                Layout.fillWidth: true
                titleKey: "phone.feature." + modelData.key
                MSwitch {
                    checked: !!root._plugins[modelData.plugin]
                    onToggled: (v) => PhoneConnect.setPlugin(root.phone.id, modelData.plugin, v)
                }
            }
        }
    }

    // Ringing is loud and only the phone can stop it: ask first.
    MDialog {
        id: ringAsk
        anchors.fill: parent
        titleKey: "phone.ringTitle"
        bodyKey: "phone.ringBody"
        bodyParams: ({ name: root.phone ? String(root.phone.name || "") : "" })
        confirmKey: "phone.ringConfirm"
        cancelKey: "phone.cancel"
        onConfirmed: {
            ringAsk.open = false;
            if (root.phone)
                PhoneConnect.ring(root.phone.id);
        }
        onCancelled: ringAsk.open = false
    }
}
