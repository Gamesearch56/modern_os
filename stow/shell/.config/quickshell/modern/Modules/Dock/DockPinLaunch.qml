import QtQuick
import "../../Commons"
import "../../Services"

// What a dock pin shows while its program opens, and once it runs.
// While AppLaunch has the pin's id the icon grows a little and hops
// away from the screen edge, like the macOS dock. When the window is on
// screen the hop settles and the icon pops once. A small dot in the
// primary color at the screen edge marks a program with an open window;
// it breathes while the program opens and fades out when it closes.
// The pin reads `hopX`, `hopY` and `iconScale` for its icon.
Item {
    id: root

    property string appId: ""
    property string edge: "bottom"
    // The icon's box inside the pin, for centring the dot on it.
    property Item iconBox: null

    readonly property bool opening: AppLaunch.opening(root.appId)
    readonly property bool running: Dock.isRunning(root.appId)
    readonly property bool _motion: Motion.scale !== 0
    readonly property real _away: root.edge === "bottom" || root.edge === "right" ? -1 : 1
    readonly property bool _side: root.edge === "left" || root.edge === "right"

    property real hop: 0
    property real _land: 1
    readonly property real hopX: root._side ? root.hop * root._away : 0
    readonly property real hopY: root._side ? 0 : root.hop * root._away
    readonly property real iconScale: (root.opening && root._motion ? Motion.dockLaunchGrow : 1) * root._land

    // macOS style: rise quickly, fall back with gravity, repeat.
    SequentialAnimation {
        id: bounce
        running: root.opening && root._motion
        loops: Animation.Infinite
        NumberAnimation {
            target: root
            property: "hop"
            to: DockLayout.hop
            duration: Motion.dockHopMs
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root
            property: "hop"
            to: 0
            duration: Motion.dockHopMs
            easing.type: Easing.InQuad
        }
        onRunningChanged: {
            if (!running && root.hop !== 0)
                settle.restart();
        }
    }

    NumberAnimation {
        id: settle
        target: root
        property: "hop"
        to: 0
        duration: Motion.shortMs
        easing.bezierCurve: Motion.easingEmphasizedDecelerate
    }

    SequentialAnimation {
        id: land
        NumberAnimation {
            target: root
            property: "_land"
            to: Motion.dockLand
            duration: Motion.shortMs
            easing.bezierCurve: Motion.easingEmphasizedDecelerate
        }
        NumberAnimation {
            target: root
            property: "_land"
            to: 1
            duration: Motion.mediumMs
            easing.bezierCurve: Motion.easingEmphasized
        }
    }

    Connections {
        target: AppLaunch
        function onFinished(id, address) {
            if (!root._motion || !address.length)
                return;
            if (id === String(root.appId).replace(/\.desktop$/i, ""))
                land.restart();
        }
    }

    Rectangle {
        id: dot
        // Sits in the pin's spare margin at the screen edge, under the
        // caption when names are shown, centred on the icon.
        readonly property real size: Tokens.spacing.xs
        width: dot.size
        height: dot.size
        radius: Tokens.radius.full
        color: Colors.color.primary
        visible: opacity > 0
        opacity: root.running || root.opening ? 1 : 0
        // Pushed out into the strip's padding, so it keeps a gap to the icon.
        readonly property real off: Math.min(Tokens.spacing.xs, Math.max(0, (DockLayout.cross
            - (root._side ? root.width : root.height)) / 2))
        x: {
            if (root.edge === "left")
                return -dot.off;
            if (root.edge === "right")
                return root.width - dot.size + dot.off;
            const box = root.iconBox;
            return Math.round(box ? box.x + (box.width - dot.size) / 2 : (root.width - dot.size) / 2);
        }
        y: {
            if (root.edge === "top")
                return -dot.off;
            if (root.edge === "bottom")
                return root.height - dot.size + dot.off;
            const box = root.iconBox;
            return Math.round(box ? box.y + (box.height - dot.size) / 2 : (root.height - dot.size) / 2);
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Motion.mediumMs
                easing.bezierCurve: Motion.easingStandard
            }
        }

        SequentialAnimation on scale {
            running: root.opening && root._motion
            loops: Animation.Infinite
            alwaysRunToEnd: true
            NumberAnimation {
                to: 0.6
                duration: Motion.dockHopMs
                easing.bezierCurve: Motion.easingStandard
            }
            NumberAnimation {
                to: 1
                duration: Motion.dockHopMs
                easing.bezierCurve: Motion.easingStandard
            }
        }
    }
}
