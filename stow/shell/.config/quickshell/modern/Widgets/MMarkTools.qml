import QtQuick
import QtQuick.Layouts
import "../Commons"

// The drawing tools, inks and thicknesses of an edit mode's bar
// (Imageviewer, Mediaplayer), as one row. Labels come from marks.tools.*,
// marks.colors.<n> and marks.sizes.<n>; the choice goes out as signals.
// The chosen tool clicked again is dropped (toolChosen("")).
RowLayout {
    id: root

    property var tools: []
    property string tool: ""
    property var colors: []
    property int colorIndex: 0
    property int levels: 3
    property int level: 0
    property color ink: Colors.color.error

    readonly property var _icons: ({
        pen: "draw-freehand", highlight: "draw-highlight", rect: "draw-rectangle", ellipse: "draw-ellipse",
        arrow: "draw-arrow", text: "draw-text", pixelate: "pixelate", crop: "transform-crop"
    })
    readonly property real _dot: Tokens.spacing.lg

    signal toolChosen(string tool)
    signal colorChosen(int index)
    signal levelChosen(int level)

    spacing: Tokens.spacing.xxs

    Repeater {
        model: root.tools
        delegate: MIconButton {
            required property string modelData
            iconName: root._icons[modelData] || ""
            key: "marks.tools." + modelData
            tip: true
            tipEdge: "top"
            checked: root.tool === modelData
            onClicked: root.toolChosen(root.tool === modelData ? "" : modelData)
        }
    }

    MDivider {
        Layout.preferredWidth: Tokens.stroke.hairline
        Layout.preferredHeight: Tokens.spacing.xl
        Layout.leftMargin: Tokens.spacing.xs
        Layout.rightMargin: Tokens.spacing.xs
    }

    // The inks get more room than the buttons around them: dots this small
    // run together.
    RowLayout {
        spacing: Tokens.spacing.sm

        Repeater {
            model: root.colors
            delegate: Rectangle {
                required property var modelData
                required property int index
                readonly property bool chosen: root.colorIndex === index
                Layout.preferredWidth: root._dot
                Layout.preferredHeight: root._dot
                radius: width / 2
                color: modelData
                border.color: chosen ? Colors.color.primary : Colors.color.outline
                border.width: chosen ? Tokens.stroke.focus * 1.5 : Tokens.stroke.hairline
                Accessible.role: Accessible.RadioButton
                Accessible.name: I18n.t("marks.colors." + index)
                Accessible.checked: chosen

                TapHandler {
                    cursorShape: Qt.PointingHandCursor
                    onTapped: root.colorChosen(index)
                }
            }
        }
    }

    MDivider {
        Layout.preferredWidth: Tokens.stroke.hairline
        Layout.preferredHeight: Tokens.spacing.xl
        Layout.leftMargin: Tokens.spacing.xs
        Layout.rightMargin: Tokens.spacing.xs
    }

    Repeater {
        model: root.levels
        delegate: MIconButton {
            required property int index
            key: "marks.sizes." + index
            tip: true
            tipEdge: "top"
            checked: root.level === index
            onClicked: root.levelChosen(index)

            Rectangle {
                anchors.centerIn: parent
                width: Tokens.spacing.xs * (index + 1) + Tokens.spacing.xxs
                height: width
                radius: width / 2
                color: root.ink
                border.color: Colors.color.outline
                border.width: Tokens.stroke.hairline
            }
        }
    }
}
