import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "."

ColumnLayout {
    id: root
    spacing: Tokens.spacing.lg

    Component.onCompleted: {
        Storage.watching = true;
        StorageUsage.watching = true;
    }
    Component.onDestruction: {
        Storage.watching = false;
        StorageUsage.watching = false;
    }

    SystemCard {
        id: systemCard
        visible: (Storage.systemDrive && Storage.systemDrive.name)
            || Storage.internal.length > 0
        Layout.fillWidth: true
    }
    MEmptyState {
        visible: Storage.internal.length === 0
        Layout.fillWidth: true
        Layout.preferredHeight: Tokens.spacing.xxl * 4
        iconName: "drive-harddisk"
        titleKey: "settings.storage.emptyInternal"
    }

    MSectionHeader {
        visible: Storage.otherInternal.length > 0
        key: "settings.storage.otherDrives"
        topMargin: Tokens.spacing.xl
    }
    Repeater {
        id: otherRep
        model: Storage.otherInternal.length
        DriveCard {
            required property int index
            drive: Storage.otherInternal[index]
        }
    }

    MSectionHeader {
        key: "settings.storage.external"
        topMargin: Tokens.spacing.xl
    }
    Repeater {
        id: externalRep
        model: Storage.external.length
        DriveCard {
            required property int index
            drive: Storage.external[index]
        }
    }
    MEmptyState {
        visible: Storage.external.length === 0
        Layout.fillWidth: true
        Layout.preferredHeight: Tokens.spacing.xxl * 4
        iconName: "drive-removable-media"
        titleKey: "settings.storage.emptyExternal"
    }

    function _flickable() {
        let p = root.parent;
        while (p) {
            if (p.flickableDirection !== undefined)
                return p;
            p = p.parent;
        }
        return null;
    }

    function _card(name: string) {
        const sys = Storage.systemDrive;
        if (sys && String(sys.name || "") === name)
            return systemCard;
        const reps = [otherRep, externalRep];
        for (let r = 0; r < reps.length; r++) {
            const rep = reps[r];
            for (let i = 0; i < rep.count; i++) {
                const card = rep.itemAt(i);
                const drive = card ? card.drive : null;
                if (drive && String(drive.name || "") === name)
                    return card;
            }
        }
        return null;
    }

    function _scrollToDrive() {
        const want = String(Settings.subsectionId || "");
        if (!want.length)
            return;
        const flick = root._flickable();
        const card = root._card(want);
        if (!flick || !card || card.height <= 0)
            return;
        const pos = card.mapToItem(flick.contentItem, 0, 0);
        const maxY = Math.max(0, flick.contentHeight - flick.height);
        flick.contentY = Math.min(maxY, Math.max(0, pos.y - Tokens.spacing.md));
        Settings.subsectionId = "";
    }

    Connections {
        target: Settings
        function onSubsectionIdChanged() { Qt.callLater(root._scrollToDrive); }
    }
    Connections {
        target: Storage
        function onExternalChanged() { Qt.callLater(root._scrollToDrive); }
    }
    onImplicitHeightChanged: Qt.callLater(root._scrollToDrive)
}
