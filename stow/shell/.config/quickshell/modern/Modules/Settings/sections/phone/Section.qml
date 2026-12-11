import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "."

// Settings → Smartphone: pair a phone (KDE Connect), choose what it may
// do with this computer, and the commands it can run here.
ColumnLayout {
    id: root
    spacing: Tokens.spacing.lg

    readonly property bool live: PhoneConnect.enabled && !PhoneConnect.missing

    readonly property bool _commands: root.live
        && (root.current === null || PhoneConnect.supports(root.current, "kdeconnect_runcommand"))
    readonly property bool _hasDevices: PhoneConnect.paired.length + PhoneConnect.nearby.length > 0
    // The paired phone the feature switches apply to.
    property string chosen: ""
    readonly property var current: {
        const list = PhoneConnect.paired;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === root.chosen)
                return list[i];
        }
        return list.length ? list[0] : null;
    }

    Component.onCompleted: PhoneConnect.watch()
    Component.onDestruction: PhoneConnect.unwatch()

    // The same switch as Privacy → Connected services.
    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.md
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            MText {
                key: "phone.enable"
                styleName: "titleSmall"
                Layout.fillWidth: true
            }
            MHint {
                key: "phone.enableHint"
                Layout.fillWidth: true
            }
        }
        MSwitch {
            checked: PhoneConnect.enabled
            onToggled: (v) => ConfigWrite.set("kdeconnect.enabled", v)
        }
    }

    // KDE Connect is not installed.
    RowLayout {
        visible: PhoneConnect.enabled && PhoneConnect.missing
        Layout.fillWidth: true
        spacing: Tokens.spacing.md
        MHint {
            key: Passwd.canManage ? "phone.missing" : "phone.missingAdmin"
            Layout.fillWidth: true
        }
        MButton {
            visible: Passwd.canManage
            kind: "tonal"
            key: PhoneConnect.installing ? "phone.installing" : "phone.install"
            enabled: !PhoneConnect.installing
            onClicked: PhoneConnect.installKdeConnect()
        }
    }

    // Devices: the search sits by the heading and runs as a bar over the
    // list, like Wi-Fi and Bluetooth.
    RowLayout {
        visible: root.live
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.xl
        spacing: Tokens.spacing.sm
        MText {
            key: "phone.devices"
            styleName: "titleMedium"
            Layout.fillWidth: true
        }
        MIconButton {
            visible: root._hasDevices
            iconName: "view-refresh"
            key: "phone.search"
            iconSize: Tokens.icon.sm
            busy: PhoneConnect.searching
            enabled: !PhoneConnect.searching
            onClicked: PhoneConnect.search()
        }
    }
    MLinearProgress {
        visible: root.live && PhoneConnect.searching
        Layout.fillWidth: true
        indeterminate: true
    }
    Repeater {
        model: root.live ? PhoneConnect.paired.concat(PhoneConnect.nearby) : []
        DeviceCard {
            required property var modelData
            Layout.fillWidth: true
            device: modelData
            onRingAsked: (d) => {
                ringDialog.device = d;
                ringDialog.open = true;
            }
        }
    }
    // No phone yet: what to do, then the search button, centred.
    ColumnLayout {
        visible: root.live && PhoneConnect.loaded && PhoneConnect.paired.length === 0
            && PhoneConnect.nearby.length === 0
        Layout.fillWidth: true
        spacing: Tokens.spacing.sm

        MIcon {
            Layout.alignment: Qt.AlignHCenter
            name: "smartphone"
            size: Tokens.icon.lg
            tint: false
            preferSymbolic: false
        }
        MText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            key: "phone.none"
            styleName: "titleMedium"
        }
        MText {
            Layout.fillWidth: true
            Layout.maximumWidth: Tokens.panel.dialogWide
            Layout.alignment: Qt.AlignHCenter
            horizontalAlignment: Text.AlignHCenter
            key: "phone.noneHint"
            styleName: "bodyMedium"
            color: Colors.color.onSurfaceVariant
            wrapMode: Text.WordWrap
        }
    }
    MButton {
        visible: root.live && !root._hasDevices
        Layout.alignment: Qt.AlignHCenter
        kind: "tonal"
        iconName: "view-refresh-symbolic"
        key: PhoneConnect.searching ? "phone.searching" : "phone.search"
        enabled: !PhoneConnect.searching
        onClicked: PhoneConnect.search()
    }

    // What the phone may do.
    MSectionHeader {
        visible: root.live && root.current !== null
        key: "phone.features"
        hintKey: "phone.featuresHint"
        styleName: "titleMedium"
        topMargin: Tokens.spacing.xl
    }
    MField {
        visible: root.live && PhoneConnect.paired.length > 1
        labelKey: "phone.forDevice"
        MSelect {
            model: PhoneConnect.paired.map(d => ({ value: d.id, titleValue: d.name }))
            value: root.current ? root.current.id : ""
            onSelected: (v) => root.chosen = String(v)
        }
    }
    Features {
        visible: root.live && root.current !== null
        Layout.fillWidth: true
        device: root.current
    }

    // Commands the phone can run here (gone for a phone that cannot).
    MSectionHeader {
        visible: root._commands
        key: "phone.commands"
        hintKey: "phone.commandsHint"
        styleName: "titleMedium"
        topMargin: Tokens.spacing.xl
    }
    Commands {
        visible: root._commands
        Layout.fillWidth: true
    }

    // Find my phone rings at full volume, even on silent, until it is
    // stopped on the phone; say so before it starts.
    MDialog {
        id: ringDialog
        property var device: null
        parent: root.Window.window ? root.Window.window.contentItem : root
        anchors.fill: parent
        titleKey: "phone.ringTitle"
        bodyKey: "phone.ringBody"
        bodyParams: ({ name: ringDialog.device ? String(ringDialog.device.name || "") : "" })
        confirmKey: "phone.ringConfirm"
        cancelKey: "phone.cancel"
        onConfirmed: {
            ringDialog.open = false;
            if (ringDialog.device)
                PhoneConnect.ring(ringDialog.device.id);
        }
        onCancelled: ringDialog.open = false
    }
}
