// MD3 indeterminate circular progress: a primary-colored arc that turns
// while it grows and shrinks. `running: false` (or Motion.scale 0) keeps
// a still three-quarter arc, so the state stays readable without motion.
// Token colors and sizes only.
import QtQuick
import "../Commons"

Item {
    id: root

    property bool running: true
    property real stroke: Tokens.stroke.focus * 2
    property color color: Colors.color.primary

    readonly property bool _moving: root.running && root.visible && Motion.scale !== 0
    // Share of the circle the arc covers; animated between 0.1 and 0.75.
    property real _sweep: 0.75
    // Where the arc starts, turning on top of the item's rotation.
    property real _head: 0
    property real _base: 0

    implicitWidth: Tokens.icon.md
    implicitHeight: Tokens.icon.md

    on_SweepChanged: arc.requestPaint()
    on_HeadChanged: arc.requestPaint()
    onColorChanged: arc.requestPaint()

    Canvas {
        id: arc
        anchors.fill: parent
        antialiasing: true
        RotationAnimation on rotation {
            running: root._moving
            from: 0
            to: 360
            duration: Motion.spinnerTurnMs
            loops: Animation.Infinite
        }
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const r = Math.min(width, height) / 2 - root.stroke / 2;
            if (r <= 0)
                return;
            const start = (root._base + root._head) * 2 * Math.PI - Math.PI / 2;
            ctx.beginPath();
            ctx.arc(width / 2, height / 2, r, start, start + root._sweep * 2 * Math.PI);
            ctx.lineWidth = root.stroke;
            ctx.lineCap = "round";
            ctx.strokeStyle = root.color;
            ctx.stroke();
        }
    }

    // Grow with the head still, then shrink by pulling the tail along.
    SequentialAnimation {
        running: root._moving
        loops: Animation.Infinite
        onRunningChanged: {
            if (!running) {
                root._sweep = 0.75;
                root._head = 0;
                root._base = 0;
            }
        }
        NumberAnimation {
            target: root
            property: "_sweep"
            from: 0.1
            to: 0.75
            duration: Motion.spinnerSweepMs / 2
            easing.bezierCurve: Motion.easingStandard
        }
        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "_sweep"
                to: 0.1
                duration: Motion.spinnerSweepMs / 2
                easing.bezierCurve: Motion.easingStandard
            }
            NumberAnimation {
                target: root
                property: "_head"
                from: 0
                to: 0.65
                duration: Motion.spinnerSweepMs / 2
                easing.bezierCurve: Motion.easingStandard
            }
        }
        // Carry the head forward so the next grow starts where this ended.
        ScriptAction {
            script: {
                root._base = (root._base + 0.65) % 1;
                root._head = 0;
            }
        }
    }
}
