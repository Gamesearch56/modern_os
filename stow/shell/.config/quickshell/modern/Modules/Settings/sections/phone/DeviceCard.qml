import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

// One phone: name, state (connected, battery, away, not paired) and what
// can be done with it.
MCard {
    id: root

    property var device: ({})

    // Ringing is loud and stopped on the phone: Section asks first.
    signal ringAsked(var device)

    readonly property bool connected: !!root.device.paired && !!root.device.reachable
    readonly property string _icon: {
        const t = String(root.device.type || "");
        if (t === "tablet")
            return "tablet";
        if (t === "desktop" || t === "laptop")
            return "computer";
        return "phone";
    }
    readonly property string _state: {
        if (!root.device.paired)
            return I18n.t("phone.statusNew");
        if (!root.device.reachable)
            return I18n.t("phone.statusAway");
        if (root.device.battery !== undefined)
            return I18n.t(root.device.charging ? "phone.statusCharging" : "phone.statusBattery",
                { percent: root.device.battery });
        return I18n.t("phone.statusConnected");
    }

    level: 1
    padding: Tokens.spacing.md
    implicitHeight: col.implicitHeight + root.padding * 2

    Accessible.role: Accessible.Grouping
    Accessible.name: String(root.device.name || "") + ", " + root._state

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.spacing.md

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.md
            MIcon {
                name: root._icon
                size: Tokens.icon.lg
                tint: false
                preferSymbolic: false
                opacity: root.connected || !root.device.paired ? 1 : Tokens.dimmedOpacity
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                MText {
                    value: String(root.device.name || "")
                    styleName: "titleSmall"
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                MText {
                    value: root._state
                    styleName: "bodySmall"
                    color: root.connected ? Colors.color.primary : Colors.color.onSurfaceVariant
                    Layout.fillWidth: true
                }
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.sm

            MButton {
                visible: !root.device.paired
                kind: "filled"
                key: "phone.pair"
                onClicked: PhoneConnect.pair(root.device.id)
            }
            MButton {
                visible: root.connected && PhoneConnect.supports(root.device, "kdeconnect_findmyphone")
                kind: "tonal"
                iconName: "audio-volume-high-symbolic"
                key: "phone.ring"
                onClicked: root.ringAsked(root.device)
            }
            MButton {
                visible: root.connected && !!(root.device.plugins || {}).kdeconnect_sftp
                    && PhoneConnect.supports(root.device, "kdeconnect_sftp")
                kind: "tonal"
                iconName: "folder-symbolic"
                key: "phone.browse"
                onClicked: PhoneConnect.browse(root.device.id)
            }
            MButton {
                visible: !!root.device.paired
                kind: "text"
                key: "phone.unpair"
                onClicked: PhoneConnect.unpair(root.device.id)
            }
        }
    }
}
