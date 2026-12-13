// Modal dialog: scrim + centered glass card (Settings wash, hairline
// only — not a window chrome). Forget stays as error text on the left.
// cancelLeading puts Cancel on the left and that error action beside Confirm.
import QtQuick
import QtQuick.Layouts
import "../Commons"

FocusScope {
    id: root

    property bool open: false
    property string titleKey: ""
    property var titleParams: ({})
    property string titleValue: ""
    property string bodyKey: ""
    property var bodyParams: ({})
    property string confirmKey: "powerMenu.confirmTitle"
    property string cancelKey: "powerMenu.cancel"
    property string destructiveKey: ""
    property bool destructive: false
    property bool cancelLeading: false
    property bool confirmEnabled: true
    property bool showCancel: true
    // Off for a step where the content itself is the choice.
    property bool showConfirm: true
    property bool busy: false
    property string busyKey: ""
    property bool wide: false
    default property alias extra: extraCol.data

    signal confirmed()
    signal cancelled()
    signal destructiveClicked()

    visible: root.open || scrim.opacity > 0
    enabled: root.open
    z: 100
    activeFocusOnTab: root.open
    Accessible.role: Accessible.Dialog
    Accessible.name: root.titleKey.length > 0 ? I18n.t(root.titleKey, root.titleParams) : root.titleValue

    onOpenChanged: {
        if (!root.open)
            return;
        root.forceActiveFocus();
        Qt.callLater(() => {
            if (extraCol.children.length > 0)
                dialogWalk.focusFirst();
            else
                dialogWalk.focusLast();
        });
    }

    Rectangle {
        id: scrim
        anchors.fill: parent
        color: Colors.color.scrim
        opacity: root.open ? Tokens.overlay.scrim : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Motion.mediumMs
                easing.bezierCurve: Motion.easingEmphasized
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.cancelled()
        }
    }

    MPanelSurface {
        id: card
        // Grows past the token width when translated actions are longer.
        width: Math.min(parent.width - Tokens.spacing.xxl,
            Math.max(root.wide ? Tokens.panel.dialogWide : Tokens.panel.dialogWidth,
                actions.implicitWidth + Tokens.spacing.lg * 2))
        implicitHeight: dialogCol.implicitHeight + Tokens.spacing.lg * 2
        anchors.centerIn: parent
        scale: Motion.overlayScale(root.open)
        opacity: Motion.overlayOpacity(root.open)

        Behavior on opacity {
            enabled: Motion.overlaysFade
            NumberAnimation {
                duration: Motion.mediumMs
                easing.bezierCurve: root.open ? Motion.easingEmphasizedDecelerate : Motion.easingEmphasizedAccelerate
            }
        }
        Behavior on scale {
            enabled: Motion.overlaysZoom
            NumberAnimation {
                duration: Motion.mediumMs
                easing.bezierCurve: root.open ? Motion.easingEmphasizedDecelerate : Motion.easingEmphasizedAccelerate
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
        }

        Rectangle {
            anchors.fill: parent
            z: 20
            visible: root.busy
            radius: parent.radius
            color: Colors.color.surface

            MouseArea {
                anchors.fill: parent
            }

            Column {
                anchors.centerIn: parent
                width: parent.width - Tokens.spacing.xxl * 2
                spacing: Tokens.spacing.lg

                MLinearProgress {
                    width: parent.width
                    indeterminate: true
                }
                MText {
                    width: parent.width
                    visible: root.busyKey.length > 0
                    horizontalAlignment: Text.AlignHCenter
                    key: root.busyKey.length > 0 ? root.busyKey : "settings.users.faceSaving"
                    styleName: "bodyMedium"
                    color: Colors.color.onSurface
                }
            }
        }

        ColumnLayout {
            id: dialogCol
            x: Tokens.spacing.lg
            y: Tokens.spacing.lg
            width: parent.width - Tokens.spacing.lg * 2
            spacing: Tokens.spacing.md

            MText {
                key: root.titleKey
                params: root.titleParams
                value: root.titleValue
                styleName: "headlineSmall"
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                Layout.fillWidth: true
            }

            MText {
                visible: root.bodyKey.length > 0
                key: root.bodyKey
                params: root.bodyParams
                styleName: "bodyMedium"
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            ColumnLayout {
                id: extraCol
                visible: extraCol.children.length > 0
                Layout.fillWidth: true
                Layout.bottomMargin: Tokens.spacing.md
                spacing: Tokens.spacing.sm
            }

            RowLayout {
                id: actions
                Layout.fillWidth: true
                spacing: Tokens.spacing.sm

                MButton {
                    visible: root.showCancel && root.cancelLeading
                    kind: "text"
                    key: root.cancelKey
                    onClicked: root.cancelled()
                }

                MText {
                    visible: root.destructiveKey.length > 0 && !root.cancelLeading
                    key: root.destructiveKey
                    styleName: "labelLarge"
                    color: Colors.color.error
                    opacity: leftHover.containsMouse || leftHover.pressed ? 0.72 : 1
                    Layout.alignment: Qt.AlignVCenter
                    Accessible.role: Accessible.Button
                    Accessible.name: visible ? I18n.t(root.destructiveKey) : ""
                    Accessible.onPressAction: root.destructiveClicked()
                    activeFocusOnTab: visible
                    Behavior on opacity { NumberAnimation { duration: Motion.shortMs; easing.bezierCurve: Motion.easingStandard } }
                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                            root.destructiveClicked();
                            event.accepted = true;
                        }
                    }
                    MouseArea {
                        id: leftHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.destructiveClicked()
                    }
                }

                Item { Layout.fillWidth: true }

                MText {
                    visible: root.destructiveKey.length > 0 && root.cancelLeading
                    key: root.destructiveKey
                    styleName: "labelLarge"
                    color: Colors.color.error
                    opacity: rightHover.containsMouse || rightHover.pressed ? 0.72 : 1
                    Layout.alignment: Qt.AlignVCenter
                    Accessible.role: Accessible.Button
                    Accessible.name: visible ? I18n.t(root.destructiveKey) : ""
                    Accessible.onPressAction: root.destructiveClicked()
                    activeFocusOnTab: visible
                    Behavior on opacity { NumberAnimation { duration: Motion.shortMs; easing.bezierCurve: Motion.easingStandard } }
                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                            root.destructiveClicked();
                            event.accepted = true;
                        }
                    }
                    MouseArea {
                        id: rightHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.destructiveClicked()
                    }
                }

                MButton {
                    visible: root.showCancel && !root.cancelLeading
                    kind: "text"
                    key: root.cancelKey
                    onClicked: root.cancelled()
                }

                MButton {
                    visible: root.showConfirm
                    kind: root.destructive ? "destructive" : "filled"
                    key: root.confirmKey
                    enabled: root.confirmEnabled
                    onClicked: root.confirmed()
                }
            }
        }
    }

    Keys.onEscapePressed: root.cancelled()
    // Confirm is a focused MButton that already handles Return/Enter.
    // A second Keys handler here double-fired confirmed() and left a
    // pending ConfigWrite.restore that wiped the next saved setting.
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Down)
            root.arrowMove(0, 1);
        else if (event.key === Qt.Key_Up)
            root.arrowMove(0, -1);
        else if (event.key === Qt.Key_Right)
            root.arrowMove(1, 0);
        else if (event.key === Qt.Key_Left)
            root.arrowMove(-1, 0);
        else if (event.key === Qt.Key_Home)
            dialogWalk.focusFirst(true);
        else if (event.key === Qt.Key_End)
            dialogWalk.focusLast(true);
        else
            return;
        event.accepted = true;
    }

    MFocusWalk {
        id: dialogWalk
        scope: card
    }

    function arrowMove(dx: int, dy: int): bool {
        dialogWalk.move(dx, dy);
        return true;
    }
}
