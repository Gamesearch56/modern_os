import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

// Settings → Design → Fensteranordnung: one card per layout, each showing
// four windows the way that layout places them. The first window is the
// one in focus.
RowLayout {
    id: root
    spacing: Tokens.spacing.sm
    Layout.fillWidth: true

    readonly property string current: WorkspaceLayout.defaultLayout

    // Windows as [x, y, width, height], parts of the screen.
    readonly property var layouts: [
        { value: "dwindle", titleKey: "settings.layouts.dwindle",
          windows: [[0, 0, 0.5, 1], [0.5, 0, 0.5, 0.5], [0.5, 0.5, 0.25, 0.5], [0.75, 0.5, 0.25, 0.5]] },
        { value: "master", titleKey: "settings.layouts.master",
          windows: [[0, 0, 0.6, 1], [0.6, 0, 0.4, 1 / 3], [0.6, 1 / 3, 0.4, 1 / 3], [0.6, 2 / 3, 0.4, 1 / 3]] },
        // Columns run on past the screen's edge; the wheel scrolls them.
        { value: "scrolling", titleKey: "settings.layouts.scrolling",
          windows: [[0.04, 0, 0.44, 1], [0.52, 0, 0.44, 1], [1.0, 0, 0.44, 1], [-0.44, 0, 0.44, 1]] }
    ]

    function _pick(value: string) {
        ConfigWrite.set("windows.layout", value);
    }

    Repeater {
        model: root.layouts

        Rectangle {
            id: card

            required property var modelData
            readonly property bool active: modelData.value === root.current

            Layout.fillWidth: true
            Layout.preferredWidth: 1
            implicitHeight: col.implicitHeight + Tokens.spacing.sm * 2
            radius: Tokens.radius.medium
            color: card.active ? Colors.color.secondaryContainer
                : (hover.hovered ? Colors.color.surfaceContainerHigh : Colors.color.surfaceContainer)
            border.width: card.active || card.activeFocus ? Tokens.stroke.focus : Tokens.stroke.hairline
            border.color: card.active || card.activeFocus ? Colors.color.primary : Colors.color.outlineVariant
            activeFocusOnTab: true
            Accessible.role: Accessible.RadioButton
            Accessible.name: I18n.t(modelData.titleKey)
            Accessible.checkable: true
            Accessible.checked: card.active
            Accessible.onPressAction: root._pick(modelData.value)
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    root._pick(card.modelData.value);
                    event.accepted = true;
                }
            }

            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root._pick(card.modelData.value) }

            ColumnLayout {
                id: col
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Tokens.spacing.sm
                spacing: Tokens.spacing.sm

                // A small screen with its windows.
                Rectangle {
                    id: screen
                    Layout.fillWidth: true
                    implicitHeight: Math.round(width * 10 / 16)
                    radius: Tokens.radius.small
                    color: Colors.color.surfaceContainerHighest
                    clip: true

                    readonly property real pad: Tokens.spacing.xs
                    readonly property real gap: Tokens.spacing.xxs * 1.5

                    Repeater {
                        model: card.modelData.windows
                        Rectangle {
                            required property var modelData
                            required property int index
                            readonly property real areaW: screen.width - screen.pad * 2
                            readonly property real areaH: screen.height - screen.pad * 2
                            x: screen.pad + modelData[0] * areaW + screen.gap / 2
                            y: screen.pad + modelData[1] * areaH + screen.gap / 2
                            width: Math.max(0, modelData[2] * areaW - screen.gap)
                            height: Math.max(0, modelData[3] * areaH - screen.gap)
                            radius: Tokens.radius.small / 2
                            color: index === 0 ? Colors.color.primary : Colors.color.surfaceContainerLow
                            opacity: index === 0 || card.active ? 1 : 0.85
                            border.width: Tokens.stroke.hairline
                            border.color: index === 0 ? Colors.color.primary : Colors.color.outline
                        }
                    }
                }

                MText {
                    key: card.modelData.titleKey
                    styleName: "labelLarge"
                    color: card.active ? Colors.color.onSecondaryContainer : Colors.color.onSurface
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }
    }
}
