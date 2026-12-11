import QtQuick
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "../../"

// Bar: your phone (Settings → Smartphone). Off by default; turn it on
// under Settings → Bar. With a phone connected it shows the battery and
// opens a menu; without one it opens the Smartphone settings.
Item {
    id: root
    property var barScreen: null
    implicitWidth: chip.implicitWidth
    implicitHeight: BarLayout.height

    readonly property var phone: PhoneConnect.enabled ? PhoneConnect.connected : null
    readonly property bool _battery: !!root.phone && root.phone.battery !== undefined
        && !!(root.phone.plugins || {}).kdeconnect_battery
        && PhoneConnect.supports(root.phone, "kdeconnect_battery")

    Component.onCompleted: PhoneConnect.watchBar()
    Component.onDestruction: PhoneConnect.unwatchBar()

    BarIconLabel {
        id: chip
        anchors.centerIn: parent
        iconName: "smartphone-symbolic"
        key: "bar.phone"
        label: root._battery ? String(root.phone.battery) + " %" : ""
        showLabel: !BarLayout.vertical
        checked: popup.open || (Settings.open && Settings.sectionId === "phone")
        alert: root._battery && root.phone.battery <= 15 && !root.phone.charging
        onClicked: {
            if (!root.phone) {
                Settings.openAt("phone", "");
                return;
            }
            popup.open = !popup.open;
        }
    }

    BarLayerPopup {
        id: popup
        open: false
        anchorItem: root
        barScreen: root.barScreen
        panelWidth: Tokens.spacing.xxl * 12
        panelHeight: (panel.item ? panel.item.implicitHeight : Tokens.spacing.xxl * 8) + Tokens.spacing.md * 2
        hAlign: Qt.AlignHCenter
        onOpenChanged: {
            if (popup.open)
                PhoneConnect.watch();
            else
                PhoneConnect.unwatch();
        }

        Loader {
            id: panel
            active: popup.open && !!root.phone
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: item ? item.implicitHeight : parent.height
            source: Qt.resolvedUrl("Panel.qml")
            onLoaded: {
                if (!item)
                    return;
                item.width = Qt.binding(() => panel.width);
                item.phone = Qt.binding(() => root.phone);
                item.closeMenu.connect(() => popup.open = false);
            }
        }
    }

    // The phone went away while the menu was open.
    onPhoneChanged: {
        if (!root.phone)
            popup.open = false;
    }
}
