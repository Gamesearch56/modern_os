import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

// The Properties dialog's General page for a file or folder: what it is,
// where it is, how big it is (a folder's contents are counted while the
// dialog is open), picture size or length, its dates, and how full the
// drive it sits on is.
ColumnLayout {
    id: root

    readonly property var info: FilesInfo.info || ({})
    readonly property var count: FilesInfo.count || ({})
    readonly property var vol: root.info.volume || ({})

    function _bytes(n: real): string {
        return Number(n).toLocaleString(Qt.locale(), "f", 0);
    }

    function _size(): string {
        if (!root.info.ok)
            return "";
        if (!root.info.dir)
            return I18n.t("files.properties.sizeBytes", { size: facts.sizeText(root.info), bytes: root._bytes(root.info.size) });
        if (FilesInfo.counting)
            return I18n.t("files.properties.counting");
        if (!root.count.ok)
            return "";
        const shown = I18n.t("files.properties.sizeBytes", { size: facts.sizeText(root.count), bytes: root._bytes(root.count.size) });
        return root.count.partial ? I18n.t("files.properties.atLeast", { size: shown }) : shown;
    }

    function _duration(sec: real): string {
        const s = Math.round(Number(sec) || 0);
        if (s <= 0)
            return "";
        const h = Math.floor(s / 3600);
        const m = Math.floor(s / 60) % 60;
        const pad = (n) => (n < 10 ? "0" : "") + n;
        return (h > 0 ? h + ":" + pad(m) : String(m)) + ":" + pad(s % 60);
    }

    Layout.fillWidth: true
    spacing: Tokens.spacing.sm

    FileFacts {
        id: facts
    }

    PropsRow {
        labelKey: "files.details.type"
        value: !root.info.ok ? "" : root.info.dir ? I18n.t("files.details.folder")
            : (root.info.mimeName ? root.info.mimeName + " (" + root.info.mime + ")" : String(root.info.mime || ""))
    }
    PropsRow {
        labelKey: "files.properties.location"
        value: String(root.info.folder || "")
    }
    PropsRow {
        labelKey: "files.properties.linkTo"
        value: root.info.link ? String(root.info.target || "") : ""
    }
    PropsRow {
        labelKey: "files.details.size"
        value: root._size()
    }
    PropsRow {
        labelKey: "files.properties.contents"
        value: root.info.dir && root.count.ok
            ? I18n.t("files.properties.contentsValue", { dirs: root.count.dirs, files: root.count.files }) : ""
    }
    PropsRow {
        labelKey: "files.properties.dimensions"
        value: root.info.width ? I18n.t("files.properties.pixels", { width: root.info.width, height: root.info.height }) : ""
    }
    PropsRow {
        labelKey: "files.properties.duration"
        value: root._duration(root.info.duration)
    }

    MDivider {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.xs
        Layout.bottomMargin: Tokens.spacing.xs
    }

    PropsRow {
        labelKey: "files.details.created"
        value: root.info.created > 0 ? facts.dateText(root.info.created) : ""
    }
    PropsRow {
        labelKey: "files.details.updated"
        value: root.info.ok ? facts.dateText(root.info.mtime) : ""
    }
    PropsRow {
        labelKey: "files.properties.opened"
        value: root.info.ok ? facts.dateText(root.info.atime) : ""
    }

    MDivider {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.xs
        Layout.bottomMargin: Tokens.spacing.xs
        visible: usage.visible
    }

    PropsUsage {
        id: usage
        titleKey: "files.properties.onDrive"
        titleParams: ({ mount: String(root.vol.mount || ""), fs: String(root.vol.fstype || "") })
        used: Number(root.vol.used) || 0
        free: Number(root.vol.free) || 0
        total: Number(root.vol.total) || 0
    }
}
