import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

// The Properties dialog for a mounted drive: how full it is, and what it
// is (name, file system, model, connection, where it is mounted, whether
// it can be written). Opening it and ejecting it are the dialog's buttons.
ColumnLayout {
    id: root

    readonly property var drive: FilesInfo.drive || ({})
    readonly property string _connection: String(root.drive.connection || "")

    function _connectionText(): string {
        if (!root._connection.length)
            return "";
        const known = ["usb", "sata", "nvme", "ata", "mmc", "virtio", "scsi"];
        return known.indexOf(root._connection) >= 0
            ? I18n.t("files.properties.drive.connections." + root._connection) : root._connection.toUpperCase();
    }

    Layout.fillWidth: true
    spacing: Tokens.spacing.sm

    MLinearProgress {
        Layout.fillWidth: true
        visible: !root.drive.ok && root.drive.error === undefined
        indeterminate: true
    }

    PropsUsage {
        titleKey: "files.properties.drive.space"
        used: Number(root.drive.used) || 0
        free: Number(root.drive.free) || 0
        total: Number(root.drive.total) || 0
    }

    MDivider {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.xs
        Layout.bottomMargin: Tokens.spacing.xs
    }

    PropsRow {
        labelKey: "files.properties.drive.label"
        value: String(root.drive.label || "")
    }
    PropsRow {
        labelKey: "files.properties.drive.filesystem"
        value: String(root.drive.fstype || "")
    }
    PropsRow {
        labelKey: "files.properties.drive.capacity"
        value: Number(root.drive.size) > 0 ? Storage.formatBytes(root.drive.size) : ""
    }
    PropsRow {
        labelKey: "files.properties.drive.model"
        value: [String(root.drive.vendor || ""), String(root.drive.model || "")]
            .filter(s => s.length && s.indexOf("0x") !== 0).join(" ")
    }
    PropsRow {
        labelKey: "files.properties.drive.connection"
        value: root._connectionText()
    }
    PropsRow {
        labelKey: "files.properties.drive.mount"
        value: String(root.drive.mount || "")
    }
    PropsRow {
        labelKey: "files.properties.drive.device"
        value: String(root.drive.device || "")
    }
    PropsRow {
        labelKey: "files.properties.drive.access"
        value: root.drive.ok ? I18n.t(root.drive.readOnly ? "files.properties.drive.readOnly" : "files.properties.drive.readWrite") : ""
    }
}
