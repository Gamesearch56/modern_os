import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Services"
import "../../Widgets"
import "playops.js" as Ops

// Facts about the file that is playing, floating over it the same way
// the image viewer shows picture details.
Rectangle {
    id: root

    property real pixelWidth: 0
    property real pixelHeight: 0
    property real length: 0

    readonly property var _size: Ops.sizeParts(PlayerDoc.info.size)
    readonly property var _when: Ops.mtimeDate(PlayerDoc.info.mtime)
    readonly property var rows: [
        { key: "player.info.dimensions", value: root.pixelWidth > 0
            ? I18n.t("player.info.pixels", { width: root.pixelWidth, height: root.pixelHeight }) : "" },
        { key: "player.info.duration", value: root.length > 0 ? Ops.clock(root.length) : "" },
        { key: "player.info.size", value: root._size ? I18n.t("player.units." + root._size.unit, { value: root._number(root._size.value) }) : "" },
        { key: "player.info.type", value: String(PlayerDoc.info.mime || "") },
        { key: "player.info.modified", value: root._when
            ? DateTime.formatDate(root._when, Config.language.dateFormat) + " "
                + DateTime.formatTime(root._when, Config.language.timeFormat, false) : "" },
        { key: "player.info.folder", value: PlayerDoc.folder.length ? XdgDirs.toTilde(PlayerDoc.folder) : "" }
    ]

    function _number(v: real): string {
        return Number(v).toLocaleString(Qt.locale(I18n.activeLang), "f", Number.isInteger(v) ? 0 : 1);
    }

    implicitWidth: Tokens.spacing.xxl * 7
    implicitHeight: column.implicitHeight + Tokens.spacing.lg * 2
    radius: Tokens.radius.large
    color: Colors.color.surfaceContainer
    border.color: Colors.color.outlineVariant
    border.width: Tokens.stroke.hairline
    Accessible.role: Accessible.Pane
    Accessible.name: I18n.t("player.info.title")

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: Tokens.spacing.lg
        spacing: Tokens.spacing.sm

        MText {
            key: "player.info.title"
            styleName: "titleSmall"
        }

        Repeater {
            model: root.rows
            delegate: ColumnLayout {
                required property var modelData
                visible: modelData.value.length > 0
                Layout.fillWidth: true
                spacing: 0

                MText {
                    key: modelData.key
                    styleName: "labelMedium"
                    color: Colors.color.onSurfaceVariant
                }
                MText {
                    Layout.fillWidth: true
                    value: modelData.value
                    styleName: "bodyMedium"
                    wrapMode: Text.WrapAnywhere
                }
            }
        }
    }

    // A press here must not pause the video underneath.
    MouseArea {
        anchors.fill: parent
        onPressed: (mouse) => mouse.accepted = true
    }
}
