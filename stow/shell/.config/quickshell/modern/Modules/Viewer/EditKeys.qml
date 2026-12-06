import QtQuick
import "../../Services"

// Keys while editing: undo, redo, save a copy, and Escape, which first
// drops text being typed and otherwise leaves edit mode (asking when
// there are marks to lose). The viewer's own keys are off meanwhile, so
// letters can be typed into a text mark.
Item {
    id: root

    property bool armed: false
    property var bar: null
    property var markLayer: null

    Shortcut {
        enabled: root.armed
        sequences: [StandardKey.Undo]
        onActivated: ViewerEdit.undo()
    }

    Shortcut {
        enabled: root.armed
        sequences: [StandardKey.Redo, "Ctrl+Y"]
        onActivated: ViewerEdit.redo()
    }

    Shortcut {
        enabled: root.armed && ViewerEdit.dirty && !ViewerEdit.saving
        sequences: [StandardKey.Save]
        onActivated: {
            if (root.markLayer)
                root.markLayer.commitText();
            ViewerEdit.save("copy");
        }
    }

    Shortcut {
        enabled: root.armed
        sequences: ["Escape"]
        onActivated: {
            if (root.markLayer && root.markLayer.typingNow)
                root.markLayer.cancelText();
            else if (root.bar)
                root.bar.cancel();
        }
    }
}
