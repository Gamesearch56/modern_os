// Where the window a tour step opened sits on the tour's screen, so the
// backdrop leaves it clear and the card goes beside it (Modules/Tour).
// Hyprland's active window right after the step opened it is that window.
import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

QtObject {
    id: root

    // { x, y, w, h } on the screen, or null.
    property var rect: null
    property var screen: null

    function measure() {
        if (proc.running)
            proc.running = false;
        proc.running = true;
    }

    function clear() {
        root.again.stop();
        root.rect = null;
    }

    property Process proc: Process {
        command: ["hyprctl", "activewindow", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const w = JSON.parse(String(this.text || "{}"));
                    const at = w.at || [];
                    const size = w.size || [];
                    const sx = root.screen ? Number(root.screen.x || 0) : 0;
                    const sy = root.screen ? Number(root.screen.y || 0) : 0;
                    if (at.length === 2 && size.length === 2 && size[0] > 0 && size[1] > 0)
                        root.rect = { x: at[0] - sx, y: at[1] - sy, w: size[0], h: size[1] };
                    else
                        root.rect = null;
                } catch (e) {
                    root.rect = null;
                }
            }
        }
    }

    // A window animates, is moved by its rules, or (the Manual, its own
    // program) takes a moment to appear: look again a few times.
    property int _left: 0
    property Timer again: Timer {
        interval: Motion.durationLong
        repeat: true
        onTriggered: {
            root.measure();
            if (--root._left <= 0)
                stop();
        }
    }

    function settle() {
        root.measure();
        root._left = 3;
        root.again.restart();
    }
}
