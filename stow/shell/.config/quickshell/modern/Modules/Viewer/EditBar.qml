import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Services"
import "../../Widgets"

// The edit mode's strip under the picture: the tools, the ink, the
// thickness, undo and redo, and leaving: Save keeps a copy next to the
// picture (and on the clipboard), Overwrite replaces the picture after
// asking, Cancel asks first when there is something to lose.
Rectangle {
    id: root

    property var dialog: null
    property var markLayer: null

    // Text still being typed counts as a mark once the user saves.
    function _keepText() {
        if (root.markLayer)
            root.markLayer.commitText();
    }

    function cancel() {
        if (ViewerEdit.dirty)
            root.dialog.ask("discard", { name: ViewerDoc.name });
        else
            ViewerEdit.stop();
    }

    implicitWidth: row.implicitWidth + Tokens.spacing.sm * 2
    // In a narrow window the whole strip shrinks to fit instead of running
    // past the edges; at its full width it stays as it is.
    scale: root.parent ? Math.min(1, (root.parent.width - Tokens.spacing.md * 2) / Math.max(1, root.implicitWidth)) : 1
    transformOrigin: Item.Bottom
    implicitHeight: row.implicitHeight + Tokens.spacing.sm * 2
    radius: Tokens.radius.full
    color: Colors.color.surfaceContainer
    border.color: Colors.color.outlineVariant
    border.width: Tokens.stroke.hairline

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: Tokens.spacing.xxs

        MMarkTools {
            tools: ViewerEdit.tools
            tool: ViewerEdit.tool
            colors: Colors.markers
            colorIndex: ViewerEdit.colorIndex
            levels: ViewerEdit.levels.length
            level: ViewerEdit.level
            ink: ViewerEdit.color
            onToolChosen: (tool) => ViewerEdit.tool = tool
            onColorChosen: (index) => ViewerEdit.colorIndex = index
            onLevelChosen: (level) => ViewerEdit.level = level
        }

        MIconButton {
            Layout.leftMargin: Tokens.spacing.sm
            iconName: "edit-undo"
            key: "viewer.edit.undo"
            tip: true
            tipEdge: "top"
            enabled: ViewerEdit.canUndo
            onClicked: ViewerEdit.undo()
        }

        MIconButton {
            iconName: "edit-redo"
            key: "viewer.edit.redo"
            tip: true
            tipEdge: "top"
            enabled: ViewerEdit.canRedo
            onClicked: ViewerEdit.redo()
        }

        MButton {
            Layout.leftMargin: Tokens.spacing.sm
            kind: "text"
            key: "viewer.edit.cancel"
            onClicked: root.cancel()
        }

        MButton {
            kind: "text"
            key: "viewer.edit.overwrite"
            enabled: (ViewerEdit.dirty || (!!root.markLayer && root.markLayer.typingNow)) && !ViewerEdit.saving
                && ViewerDoc.info.writable === true
            onClicked: {
                root._keepText();
                root.dialog.ask("overwrite", { name: ViewerDoc.name });
            }
        }

        MButton {
            iconName: "document-save-as"
            key: "viewer.edit.save"
            enabled: (ViewerEdit.dirty || (!!root.markLayer && root.markLayer.typingNow)) && !ViewerEdit.saving
            busy: ViewerEdit.saving
            onClicked: {
                root._keepText();
                ViewerEdit.save("copy");
            }
        }
    }
}
