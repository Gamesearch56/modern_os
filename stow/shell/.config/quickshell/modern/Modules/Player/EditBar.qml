import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Services"
import "../../Widgets"

// The edit mode's strip above the control bar: the tools, the ink, the
// thickness, how long a new mark stays (from where it is drawn), undo and
// redo, and leaving. Save burns the marks into an MP4 copy beside the
// video, Overwrite into the video itself after asking; Cancel asks first
// when there is something to lose. Saving re-encodes and can take a while.
Rectangle {
    id: root

    property var dialog: null
    property var playback: null
    readonly property var _layer: root.playback ? root.playback.editLayer : null
    readonly property bool _pending: PlayerEdit.dirty || (!!root._layer && root._layer.typingNow)

    function _keepText() {
        if (root._layer)
            root._layer.commitText();
    }

    function cancel() {
        if (PlayerEdit.dirty)
            root.dialog.ask("discard");
        else
            PlayerEdit.stop();
    }

    function saveCopy() {
        root._keepText();
        PlayerEdit.save("copy", root.playback.editBox, root.playback.turn);
    }

    function overwrite() {
        PlayerEdit.save("overwrite", root.playback.editBox, root.playback.turn);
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
            tools: PlayerEdit.tools
            tool: PlayerEdit.tool
            colors: Colors.markers
            colorIndex: PlayerEdit.colorIndex
            levels: PlayerEdit.levels.length
            level: PlayerEdit.level
            ink: PlayerEdit.color
            onToolChosen: (tool) => PlayerEdit.tool = tool
            onColorChosen: (index) => PlayerEdit.colorIndex = index
            onLevelChosen: (level) => PlayerEdit.level = level
        }

        MText {
            Layout.leftMargin: Tokens.spacing.md
            key: "player.edit.shownFor"
            styleName: "labelLarge"
            color: Colors.color.onSurfaceVariant
        }

        MSegmented {
            model: PlayerEdit.durations.map((s, i) => ({ value: i, titleValue: I18n.t("player.edit.seconds", { n: s }) }))
            value: PlayerEdit.duration
            onSelected: (v) => PlayerEdit.duration = v
        }

        MIconButton {
            Layout.leftMargin: Tokens.spacing.sm
            iconName: "edit-undo"
            key: "player.edit.undo"
            tip: true
            tipEdge: "top"
            enabled: PlayerEdit.canUndo
            onClicked: PlayerEdit.undo()
        }

        MIconButton {
            iconName: "edit-redo"
            key: "player.edit.redo"
            tip: true
            tipEdge: "top"
            enabled: PlayerEdit.canRedo
            onClicked: PlayerEdit.redo()
        }

        MButton {
            Layout.leftMargin: Tokens.spacing.sm
            kind: "text"
            key: "player.edit.cancel"
            enabled: !PlayerEdit.saving
            onClicked: root.cancel()
        }

        MButton {
            kind: "text"
            key: "player.edit.overwrite"
            enabled: root._pending && !PlayerEdit.saving && PlayerEdit.canOverwrite
            onClicked: {
                root._keepText();
                root.dialog.ask("overwrite");
            }
        }

        MButton {
            iconName: "document-save-as"
            key: PlayerEdit.saving ? "player.edit.saving" : "player.edit.save"
            enabled: root._pending && !PlayerEdit.saving
            busy: PlayerEdit.saving
            onClicked: root.saveCopy()
        }
    }
}
