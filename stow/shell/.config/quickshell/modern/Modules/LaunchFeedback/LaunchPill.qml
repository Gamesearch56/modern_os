import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"

// One opening program: icon, "Opening {name}…" (or "Taking longer than
// usual…" once it is slow, with an X that stops the program) and a
// spinner. It waits a moment before it
// shows, so a program that opens at once never flashes a pill, and
// fades out once `closing` is set, then emits gone().
Item {
    id: root

    property string appName: ""
    property string appIcon: ""
    property bool slow: false
    property bool closing: false
    // The slow start can be stopped: shows an X.
    property bool stoppable: false

    signal gone()
    signal stopRequested()

    implicitWidth: card.implicitWidth
    implicitHeight: card.implicitHeight
    opacity: 0
    scale: Motion.overlayScale(false)

    Component.onCompleted: enter.start()
    onClosingChanged: {
        if (!root.closing)
            return;
        enter.stop();
        if (root.opacity === 0) {
            root.gone();
            return;
        }
        leave.start();
    }

    SequentialAnimation {
        id: enter
        PauseAnimation {
            duration: Motion.shortMs
        }
        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "opacity"
                to: 1
                duration: Motion.mediumMs
                easing.bezierCurve: Motion.easingEmphasizedDecelerate
            }
            NumberAnimation {
                target: root
                property: "scale"
                to: 1
                duration: Motion.mediumMs
                easing.bezierCurve: Motion.easingEmphasizedDecelerate
            }
        }
    }

    SequentialAnimation {
        id: leave
        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "opacity"
                to: 0
                duration: Motion.shortMs
                easing.bezierCurve: Motion.easingEmphasizedAccelerate
            }
            NumberAnimation {
                target: root
                property: "scale"
                to: Motion.overlayScale(false)
                duration: Motion.shortMs
                easing.bezierCurve: Motion.easingEmphasizedAccelerate
            }
        }
        ScriptAction {
            script: root.gone()
        }
    }

    Rectangle {
        id: card
        implicitWidth: row.implicitWidth + Tokens.spacing.md * 2
        implicitHeight: row.implicitHeight + Tokens.spacing.sm * 2
        width: implicitWidth
        height: implicitHeight
        radius: Tokens.radius.full
        color: Colors.color.surfaceContainerHigh
        border.width: Tokens.stroke.hairline
        border.color: Colors.color.outlineVariant

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: Tokens.spacing.md

            MIcon {
                name: root.appIcon
                size: Tokens.icon.md
                tint: false
                preferSymbolic: false
            }

            MText {
                Layout.maximumWidth: Tokens.panel.dialogWidth
                value: I18n.t(root.slow ? "launch.slow" : "launch.opening", { name: root.appName })
                styleName: "labelLarge"
                color: Colors.color.onSurface
                elide: Text.ElideRight
            }

            MSpinner {
                implicitWidth: Tokens.icon.sm
                implicitHeight: Tokens.icon.sm
                stroke: Tokens.stroke.focus + Tokens.stroke.hairline
                running: root.visible && !root.closing
            }

            MIconButton {
                visible: root.slow && root.stoppable && !root.closing
                close: true
                tabFocus: false
                size: Tokens.icon.md + Tokens.spacing.sm
                iconSize: Tokens.icon.sm
                iconName: "window-close-symbolic"
                key: "launch.stop"
                tip: true
                tipEdge: "left"
                onClicked: root.stopRequested()
            }
        }
    }
}
