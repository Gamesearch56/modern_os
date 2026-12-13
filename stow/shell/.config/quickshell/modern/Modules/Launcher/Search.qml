import QtQuick
import "../../Commons"
import "../../Widgets"

Item {
    id: root

    property alias text: field.text
    // How to use the typed searches ([{ code, text }]), shown as a card
    // while the pointer rests on the "?" in the field.
    property var helpRows: []

    signal queryEdited(string text)
    signal accepted()
    signal escaped()
    signal upPressed()
    signal downPressed()

    function focusInput() {
        field.forceActiveFocus();
    }

    implicitWidth: Tokens.spacing.xxl * 8
    implicitHeight: Tokens.spacing.xxl + Tokens.spacing.md + Tokens.spacing.xs * 2

    MSearchField {
        id: field
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Tokens.spacing.xxl + Tokens.spacing.md
        placeholderKey: "launcher.placeholder"
        trailingIcon: root.helpRows.length ? "lucide-circle-question-mark-symbolic" : ""
        escapeCloses: true
        transformOrigin: Item.Center
        scale: field.focused && Motion.overlaysZoom ? Motion.overlayFocusScale() : 1

        Behavior on scale {
            enabled: Motion.overlaysZoom
            NumberAnimation {
                duration: Motion.shortMs
                easing.bezierCurve: Motion.easingStandard
            }
        }

        onTextEdited: root.queryEdited(text)
        onAccepted: root.accepted()
        onEscaped: root.escaped()
        onUpPressed: root.upPressed()
        onDownPressed: root.downPressed()
    }

    // Over the field's "?" icon. A child of the field so it follows the
    // field's focus zoom, and as tall as the field so the pointer can't
    // slip past it; the card stays open while the pointer is on it.
    MouseArea {
        id: help
        parent: field
        visible: root.helpRows.length > 0
        width: Tokens.spacing.xxl + Tokens.spacing.sm
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        z: 3
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        // A click (or a tap on a touch screen) keeps the card open.
        onClicked: root.helpPinned = !root.helpPinned
        Accessible.role: Accessible.HelpBalloon
        Accessible.name: I18n.t("launcher.help.title")
        Accessible.description: root.helpRows.map(r => r.code + " " + r.text).join(", ")
    }

    property bool helpPinned: false
    Connections {
        target: field
        function onTextChanged() {
            root.helpPinned = false;
        }
    }
    readonly property bool _helpWanted: help.containsMouse || card.hovered || root.helpPinned

    // Moving from the "?" down to the card crosses a small gap.
    Timer {
        id: helpLinger
        interval: Motion.durationShort
    }
    on_HelpWantedChanged: if (!root._helpWanted) helpLinger.restart()

    HelpCard {
        id: card
        anchors.right: field.right
        anchors.top: field.bottom
        anchors.topMargin: Tokens.spacing.xs
        rows: root.helpRows
        shown: root._helpWanted || helpLinger.running
    }

    function forceActiveFocus() {
        root.helpPinned = false;
        field.forceActiveFocus();
    }
}
