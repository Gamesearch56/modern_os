import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

// Properties of a file, a folder (FilesInfo.mode "file") or a mounted
// drive ("drive"). A file or folder shows its icon and name (renamed here),
// then General (PropsGeneral) and Permissions (PropsAccess); Save writes
// the name, mode, group and owner together. A drive shows PropsDrive, with
// Open and, for a removable drive, Eject.
MDialog {
    id: root

    readonly property bool _drive: FilesInfo.mode === "drive"
    readonly property var _info: FilesInfo.info || ({})
    property string tab: "general"

    anchors.fill: parent
    wide: true
    open: Files.propertiesOpen
    titleKey: "files.properties.title"
    confirmKey: root._drive ? "files.properties.drive.open" : "files.properties.save"
    cancelKey: root._drive ? "files.properties.close" : "files.cancel"
    destructiveKey: root._drive && FilesInfo.drive.removable === true ? "files.menu.eject" : ""
    confirmEnabled: root._drive ? FilesInfo.drive.ok === true
        : (FilesAccess.info.canChmod === true) || root._owner.length > 0 || root._renamed || root._groupChanged
    onCancelled: Files.propertiesOpen = false
    onVisibleChanged: if (!root.visible) renameDialog.open = false
    onConfirmed: root._drive ? root._openDrive() : root._save()
    onDestructiveClicked: {
        Files.propertiesOpen = false;
        Storage.askEject(FilesInfo.driveName, String(FilesInfo.drive.label || ""), "files");
    }
    onOpenChanged: if (root.open) root.tab = "general"

    Flickable {
        id: formScroll
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(form.implicitHeight, root._room)
        contentWidth: width
        contentHeight: form.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        ColumnLayout {
            id: form
            width: formScroll.width
            spacing: Tokens.spacing.md

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.md

                MIcon {
                    Layout.alignment: Qt.AlignVCenter
                    size: Tokens.icon.lg * 2
                    tint: false
                    preferSymbolic: false
                    name: root._drive ? (FilesInfo.drive.removable ? "drive-removable-media" : "drive-harddisk")
                        : root._info.dir ? "folder" : FilesThumbs.glyph({ name: String(root._info.name || ""), dir: false })
                }

                // The name; a new one is chosen in the small rename dialog
                // and written with Save, like the other changes here.
                MText {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    value: root._drive ? String(FilesInfo.drive.label || FilesInfo.driveName || FilesInfo.path)
                        : (root._name || String(root._info.name || ""))
                    styleName: "titleLarge"
                    elide: Text.ElideMiddle
                }
                MIconButton {
                    Layout.alignment: Qt.AlignVCenter
                    visible: !root._drive
                    enabled: FilesAccess.info.editable !== false && !!FilesAccess.info.path
                    iconName: "edit-rename"
                    key: "files.properties.rename"
                    tip: true
                    onClicked: renameDialog.ask()
                }
            }

            MSegmented {
                Layout.fillWidth: true
                visible: !root._drive
                model: [
                    { value: "general", titleKey: "files.properties.tabs.general" },
                    { value: "access", titleKey: "files.properties.tabs.access" }
                ]
                value: root.tab
                onSelected: (v) => root.tab = String(v)
            }

            PropsGeneral {
                visible: !root._drive && root.tab === "general"
            }
            PropsAccess {
                visible: !root._drive && root.tab === "access"
                dialog: root
            }
            PropsDrive {
                visible: root._drive
            }
        }
    }

    // Leave room for the title and the actions so they stay on screen.
    readonly property real _room: Math.max(Tokens.spacing.xxl * 6, root.height - Tokens.spacing.xxl * 6)
    property string _bits: "000000000"
    property string _owner: ""
    property string _name: ""
    property string _group: ""
    readonly property bool _renamed: root._name.length > 0 && root._name !== String(FilesAccess.info.name || "")
    readonly property bool _groupChanged: root._group.length > 0 && root._group !== String(FilesAccess.info.group || "")
    readonly property var _groups: {
        const info = FilesAccess.info || {};
        const rows = info.groups || [];
        const out = [];
        const seen = {};
        const current = String(info.group || "");
        if (current.length) {
            out.push({ value: current, titleValue: current });
            seen[current] = true;
        }
        for (let i = 0; i < rows.length; i++) {
            const name = String(rows[i] || "");
            if (!name.length || seen[name])
                continue;
            seen[name] = true;
            out.push({ value: name, titleValue: name });
        }
        return out;
    }

    function _setBit(index: int, on: bool) {
        const chars = root._bits.split("");
        chars[index] = on ? "1" : "0";
        root._bits = chars.join("");
    }

    function _openDrive() {
        Files.propertiesOpen = false;
        if (String(FilesInfo.drive.mount || "").length)
            Files.go(String(FilesInfo.drive.mount), true);
    }

    function _save() {
        const info = FilesAccess.info || {};
        const name = root._renamed ? root._name : "";
        const bits = info.canChmod === true && root._bits !== String(info.bits || "") ? root._bits : "";
        const owner = (root._owner.length && info.canChown === true && root._owner !== info.owner) ? root._owner : "";
        const group = root._groupChanged && info.canChgrp === true ? root._group : "";
        if (group.length && info.path)
            FilesAccess.saveGroup(String(info.path), group);
        if ((name.length || bits.length || owner.length) && info.path)
            FilesAccess.save(String(info.path), name, bits, owner);
        Files._holdSelect = true;
        holdSel.restart();
        Files.propertiesOpen = false;
    }

    Timer {
        id: holdSel
        interval: Motion.shortMs
        onTriggered: Files._holdSelect = false
    }

    MDialog {
        id: renameDialog

        function ask() {
            nameField.text = root._name || String(FilesAccess.info.name || "");
            renameDialog.open = true;
            Qt.callLater(() => {
                nameField.editor.forceActiveFocus();
                nameField.editor.selectAll();
            });
        }

        function _keep() {
            const name = nameField.text.trim();
            if (!name.length || name.indexOf("/") >= 0)
                return;
            root._name = name;
            renameDialog.open = false;
        }

        // Over the Properties dialog, in the same window.
        parent: root.parent
        anchors.fill: parent
        z: root.z + 1
        titleKey: "files.properties.renameTitle"
        confirmKey: "files.menu.rename"
        cancelKey: "files.cancel"
        confirmEnabled: nameField.text.trim().length > 0 && nameField.text.indexOf("/") < 0
        onConfirmed: renameDialog._keep()
        onCancelled: renameDialog.open = false

        MTextField {
            id: nameField
            Layout.fillWidth: true
            onActiveFocusChanged: Files.typing = focused
            onAccepted: renameDialog._keep()
        }
    }

    Connections {
        target: FilesAccess
        function onInfoChanged() {
            root._bits = String(FilesAccess.info.bits || "000000000");
            root._owner = "";
            root._name = String(FilesAccess.info.name || "");
            root._group = String(FilesAccess.info.group || "");
        }
        function onSaved() { Files.refresh(); }
        function onFailed(reason) {
            Files.failed(reason);
        }
    }
}
