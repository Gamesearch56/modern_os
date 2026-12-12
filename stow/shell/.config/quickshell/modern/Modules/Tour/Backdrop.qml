import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Shapes
import "../../Commons"
import "../../Services"

// Behind the tour card: the screen dims and, where Hyprland blurs, goes
// soft, except for what the step is about (SpotRect), which stays clear
// with a pulsing outline. It sits on the Top layer: above windows, the
// bar and the dock, below the panels a step opens (launcher, control
// panel, capture tools), so those stay sharp. It takes no clicks.
PanelWindow {
    id: root

    screen: Tour.screen
    color: "transparent"
    anchors.top: true
    anchors.left: true
    anchors.right: true
    anchors.bottom: true
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "modern-tour-backdrop"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // No input anywhere: clicks reach the desktop (as DockGhost).
    mask: Region {
        width: 0
        height: 0
    }

    SpotRect {
        id: spot
        width: root.width
        height: root.height
    }

    readonly property var _r: spot.rect
    readonly property real _radius: Tokens.radius.large

    // The dim with a rounded hole: the screen, then the hole, even-odd.
    Shape {
        anchors.fill: parent
        // Smooth rounded corners on the hole.
        layer.enabled: true
        layer.samples: 4
        opacity: Tour.cardShown ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Motion.mediumMs; easing.bezierCurve: Motion.easingStandard }
        }
        ShapePath {
            fillRule: ShapePath.OddEvenFill
            strokeWidth: -1
            fillColor: Qt.rgba(Colors.color.scrim.r, Colors.color.scrim.g, Colors.color.scrim.b, Math.min(0.6, Tokens.overlay.scrim * 1.5))
            PathSvg {
                path: {
                    const W = root.width, H = root.height;
                    let d = "M0 0 H" + W + " V" + H + " H0 Z";
                    const r = root._r;
                    if (r) {
                        const k = Math.min(root._radius, r.w / 2, r.h / 2);
                        d += " M" + (r.x + k) + " " + r.y + " H" + (r.x + r.w - k)
                            + " A" + k + " " + k + " 0 0 1 " + (r.x + r.w) + " " + (r.y + k)
                            + " V" + (r.y + r.h - k)
                            + " A" + k + " " + k + " 0 0 1 " + (r.x + r.w - k) + " " + (r.y + r.h)
                            + " H" + (r.x + k)
                            + " A" + k + " " + k + " 0 0 1 " + r.x + " " + (r.y + r.h - k)
                            + " V" + (r.y + k)
                            + " A" + k + " " + k + " 0 0 1 " + (r.x + k) + " " + r.y + " Z";
                    }
                    return d;
                }
            }
        }
    }

    Rectangle {
        id: ring
        visible: root._r !== null && Tour.cardShown
        x: root._r ? root._r.x : 0
        y: root._r ? root._r.y : 0
        width: root._r ? root._r.w : 0
        height: root._r ? root._r.h : 0
        color: "transparent"
        radius: root._radius
        border.width: Tokens.stroke.focus * 2
        border.color: Colors.color.primary
        Behavior on x { NumberAnimation { duration: Motion.mediumMs; easing.bezierCurve: Motion.easingEmphasized } }
        Behavior on y { NumberAnimation { duration: Motion.mediumMs; easing.bezierCurve: Motion.easingEmphasized } }

        SequentialAnimation on opacity {
            running: ring.visible && Motion.scale !== 0
            loops: Animation.Infinite
            NumberAnimation { from: 1; to: Tokens.dimmedOpacity; duration: Motion.extraLongMs * 2; easing.type: Easing.InOutSine }
            NumberAnimation { from: Tokens.dimmedOpacity; to: 1; duration: Motion.extraLongMs * 2; easing.type: Easing.InOutSine }
        }
    }
}
