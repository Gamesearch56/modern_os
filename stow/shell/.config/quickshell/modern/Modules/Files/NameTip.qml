import QtQuick
import "../../Commons"
import "../../Services"
import "../../Widgets"

// The full name of a file or folder whose label is cut off ("ModernOS-
// git-in-I…"), shown when the pointer rests on it for
// Motion.durationNameTip: a small card under the label, in the same
// style as button hints, wrapping a very long name onto more lines.
// Gone again on leave, on a click, while renaming or under a menu.
Item {
    id: root

    // The label that may be cut off.
    property Item label: null
    property string name: ""
    property bool hovered: false
    property bool pressed: false

    readonly property bool _wanted: root.hovered && !root.pressed && !Files.covered
        && Files.renaming.length === 0 && !!root.label && root.label.truncated
    property bool _ready: false

    width: 0
    height: 0

    on_WantedChanged: {
        root._ready = false;
        if (root._wanted)
            wait.restart();
        else
            wait.stop();
    }

    Timer {
        id: wait
        interval: Motion.durationNameTip
        onTriggered: root._ready = true
    }

    MTooltip {
        anchor: root.label
        open: root._wanted && root._ready
        value: root.name
        wrap: true
        maxWidth: Tokens.panel.dialogWidth
    }
}
