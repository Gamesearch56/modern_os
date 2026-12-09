import QtQuick
import "../../Services"

// Keys while editing a video: undo, redo, save a copy, Space to play or
// pause (to find the next spot), and Escape, which first drops text being
// typed and otherwise leaves edit mode (asking when marks would be lost).
// The player's own keys are off meanwhile, so letters reach a text mark.
Item {
    id: root

    property bool armed: false
    property var bar: null
    property var playback: null
    readonly property var _layer: root.playback ? root.playback.editLayer : null
    readonly property bool _typing: !!root._layer && root._layer.typingNow

    Shortcut {
        enabled: root.armed
        sequences: [StandardKey.Undo]
        onActivated: PlayerEdit.undo()
    }

    Shortcut {
        enabled: root.armed
        sequences: [StandardKey.Redo, "Ctrl+Y"]
        onActivated: PlayerEdit.redo()
    }

    Shortcut {
        enabled: root.armed && !PlayerEdit.saving
        sequences: [StandardKey.Save]
        onActivated: root.bar.saveCopy()
    }

    Shortcut {
        enabled: root.armed && !root._typing
        sequences: ["Space"]
        onActivated: root.playback.togglePlay()
    }

    Shortcut {
        enabled: root.armed
        sequences: ["Escape"]
        onActivated: {
            if (root._typing)
                root._layer.cancelText();
            else
                root.bar.cancel();
        }
    }
}
