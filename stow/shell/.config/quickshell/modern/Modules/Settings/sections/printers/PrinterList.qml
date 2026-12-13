// The added printers, or the ones found on the network and USB.
import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

ColumnLayout {
    id: root

    property var rows: []
    property bool found: false
    property string emptyKey: ""
    property string emptyHintKey: ""
    property bool scanning: false

    signal picked(var row)

    spacing: Tokens.spacing.md

    function _state(p: var): string {
        if (!p.accepting || p.state === "disabled")
            return I18n.t("printers.state.paused");
        if (p.state === "printing")
            return I18n.t("printers.state.printing");
        return I18n.t("printers.state.ready");
    }

    MLinearProgress {
        visible: root.scanning && root.rows.length > 0
        Layout.fillWidth: true
        indeterminate: true
    }

    Repeater {
        model: root.rows.length
        MListItem {
            required property int index
            readonly property var row: root.rows[index]
            Layout.fillWidth: true
            iconName: "printer"
            preferSymbolic: false
            tintIcon: false
            titleValue: root.found ? String(row.info || row.name) : Printers.printerLabel(row)
            subtitleValue: root.found ? String(row.model || row.uri || "")
                : [root._state(row), String(row.location || "")].filter(s => s.length).join(" · ")
            onClicked: root.picked(row)
            titleAccessory: MTag {
                key: !root.found && row.name === Printers.defaultName ? "printers.default" : ""
            }
            MIcon {
                visible: root.found
                name: "list-add"
                size: Tokens.icon.sm
                color: Colors.color.primary
            }
        }
    }

    Item {
        visible: root.rows.length === 0
        Layout.fillWidth: true
        Layout.preferredHeight: Tokens.spacing.xxl * 4
        MEmptyState {
            anchors.fill: parent
            iconName: "printer"
            titleKey: root.scanning ? "printers.searching" : root.emptyKey
            hintKey: root.scanning ? "" : root.emptyHintKey
        }
        MLinearProgress {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            visible: root.scanning
            indeterminate: true
        }
    }
}
