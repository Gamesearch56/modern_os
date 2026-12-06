import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

// The Properties dialog's Permissions page: who may read and change the
// file, in words instead of nine switches. A folder's "read" includes
// opening it (r-x). A file gets one "run as a program" switch, applied to
// everyone who may read it. A mode that fits no choice shows as custom and
// stays as it is until changed. The exact mode is shown underneath.
ColumnLayout {
    id: root

    property var dialog: null
    readonly property var info: FilesAccess.info || ({})
    readonly property bool _dir: root.info.dir === true
    readonly property string _bits: root.dialog ? root.dialog._bits : "000000000"
    readonly property bool _can: root.info.canChmod === true

    function level(at: int): string {
        const r = root._bits.charAt(at) === "1";
        const w = root._bits.charAt(at + 1) === "1";
        const x = root._bits.charAt(at + 2) === "1";
        if (root._dir && r !== x)
            return "custom";
        if (!r && !w)
            return "none";
        if (r && !w)
            return "read";
        return r && w ? "readWrite" : "custom";
    }

    function setLevel(at: int, value: string) {
        if (value === "custom")
            return;
        const r = value !== "none";
        const w = value === "readWrite";
        root.dialog._setBit(at, r);
        root.dialog._setBit(at + 1, w);
        if (root._dir)
            root.dialog._setBit(at + 2, r);
        else if (!r)
            root.dialog._setBit(at + 2, false);
    }

    function setRunnable(on: bool) {
        for (const at of [0, 3, 6])
            root.dialog._setBit(at + 2, on && root._bits.charAt(at) === "1");
    }

    function _octal(): string {
        let out = "";
        for (let i = 0; i < 9; i += 3)
            out += String(parseInt(root._bits.substr(i, 3), 2));
        const letters = root._bits.split("").map((c, i) => c === "1" ? "rwx".charAt(i % 3) : "-").join("");
        return letters + " (" + out + ")";
    }

    Layout.fillWidth: true
    spacing: Tokens.spacing.sm

    MHint {
        Layout.fillWidth: true
        visible: !root._can
        key: "files.properties.notYours"
    }

    Repeater {
        model: [
            { key: "files.properties.user", at: 0 },
            { key: "files.properties.group", at: 3 },
            { key: "files.properties.others", at: 6 }
        ]
        delegate: RowLayout {
            id: band
            required property var modelData
            readonly property string current: root.level(band.modelData.at)
            Layout.fillWidth: true
            spacing: Tokens.spacing.md

            MText {
                Layout.preferredWidth: Tokens.spacing.xxl * 4
                key: band.modelData.key
                styleName: "bodyMedium"
                color: Colors.color.onSurfaceVariant
            }
            MSelect {
                Layout.fillWidth: true
                enabled: root._can
                model: [
                    { value: "none", titleKey: "files.properties.levels.none" },
                    { value: "read", titleKey: root._dir ? "files.properties.levels.openFolder" : "files.properties.levels.read" },
                    { value: "readWrite", titleKey: root._dir ? "files.properties.levels.changeFolder" : "files.properties.levels.readWrite" }
                ].concat(band.current === "custom" ? [{ value: "custom", titleKey: "files.properties.levels.custom" }] : [])
                value: band.current
                onSelected: (chosen) => root.setLevel(band.modelData.at, String(chosen))
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: !root._dir
        spacing: Tokens.spacing.md

        MText {
            Layout.fillWidth: true
            key: "files.properties.runnable"
            styleName: "bodyMedium"
            wrapMode: Text.Wrap
        }
        MSwitch {
            checked: root._bits.charAt(2) === "1"
            enabled: root._can
            nameKey: "files.properties.runnable"
            onToggled: (on) => root.setRunnable(on)
        }
    }

    PropsRow {
        labelKey: "files.properties.mode"
        value: root.info.path ? root._octal() + (root.info.setuid ? " setuid" : "") + (root.info.setgid ? " setgid" : "")
            + (root.info.sticky ? " sticky" : "") : ""
    }

    MDivider {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.xs
        Layout.bottomMargin: Tokens.spacing.xs
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.md

        MText {
            Layout.preferredWidth: Tokens.spacing.xxl * 4
            key: "files.properties.group"
            styleName: "bodyMedium"
            color: Colors.color.onSurfaceVariant
        }
        MSelect {
            Layout.fillWidth: true
            enabled: root.info.canChgrp === true
            model: root.dialog ? root.dialog._groups : []
            value: root.dialog ? root.dialog._group : ""
            onSelected: (chosen) => root.dialog._group = String(chosen || "")
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.md

        MText {
            Layout.preferredWidth: Tokens.spacing.xxl * 4
            key: "files.properties.owner"
            styleName: "bodyMedium"
            color: Colors.color.onSurfaceVariant
        }
        MTextField {
            id: owner
            Layout.fillWidth: true
            enabled: root.info.canChown === true
            text: String(root.info.owner || "")
            onTextEdited: root.dialog._owner = owner.text
            onActiveFocusChanged: Files.typing = focused
        }
    }
}
