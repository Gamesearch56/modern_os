import QtQuick
import QtQuick.Layouts
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "cursorNames.js" as Names

// Settings → Design → mouse pointer: every installed theme as a card that
// shows its arrow, hand, text and busy pointer with a plain name
// ("Bibata", "Rounded · Black"), then the size.
ColumnLayout {
    id: root
    spacing: Tokens.spacing.lg
    Layout.fillWidth: true

    readonly property string current: String(Config.design.cursorTheme ?? "")
    readonly property var themes: {
        const list = (Hypr.cursorThemes || []).slice();
        // A theme set in config.json but not installed still shows.
        if (root.current.length && !list.some(t => t.id === root.current))
            list.push({ id: root.current, name: root.current, comment: "", previews: ({}) });
        return Names.sorted(list);
    }

    Component.onCompleted: Hypr.refreshCursorThemes()

    function _pick(id: string) {
        ConfigWrite.set("design.cursorTheme", id);
        Hypr.setCursor(id, Config.design.cursorSize ?? 24);
    }

    function _look(theme: var): string {
        return Names.describe(theme).look.map(k => I18n.t(k)).join(" · ");
    }

    MField {
        labelKey: "settings.fields.cursorTheme"
        GridLayout {
            id: grid
            columns: Math.max(1, Math.floor((width + columnSpacing) / (Tokens.spacing.xxl * 7 + columnSpacing)))
            rowSpacing: Tokens.spacing.sm
            columnSpacing: Tokens.spacing.sm

            Repeater {
                model: root.themes

                Rectangle {
                    id: card

                    required property var modelData
                    readonly property bool active: modelData.id === root.current
                    readonly property var info: Names.describe(modelData)

                    Layout.fillWidth: true
                    implicitHeight: col.implicitHeight + Tokens.spacing.sm * 2
                    radius: Tokens.radius.medium
                    color: card.active ? Colors.color.secondaryContainer : Colors.color.surfaceContainer
                    border.width: card.active ? Tokens.stroke.focus : Tokens.stroke.hairline
                    border.color: card.active ? Colors.color.primary : Colors.color.outlineVariant
                    activeFocusOnTab: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: card.info.family + ", " + root._look(modelData)
                    Accessible.checkable: true
                    Accessible.checked: card.active
                    Accessible.onPressAction: root._pick(modelData.id)

                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                            root._pick(card.modelData.id);
                            event.accepted = true;
                        }
                    }

                    ColumnLayout {
                        id: col
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: Tokens.spacing.sm
                        spacing: Tokens.spacing.xs

                        // The four pointers people meet most, on a calm backdrop.
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Tokens.spacing.xxl + Tokens.spacing.sm * 2
                            radius: Tokens.radius.small
                            color: Colors.color.surfaceContainerHighest

                            Row {
                                anchors.centerIn: parent
                                spacing: Tokens.spacing.sm
                                Repeater {
                                    model: ["arrow", "hand", "text", "busy"]
                                    Image {
                                        required property string modelData
                                        readonly property string src: String((card.modelData.previews || {})[modelData] || "")
                                        visible: src.length > 0
                                        width: Tokens.spacing.xxl
                                        height: Tokens.spacing.xxl
                                        source: src.length ? "file://" + src : ""
                                        sourceSize.width: Tokens.spacing.xxl * 2
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                        smooth: true
                                    }
                                }
                            }
                        }

                        MText {
                            value: card.info.family
                            styleName: "labelLarge"
                            color: card.active ? Colors.color.onSecondaryContainer : Colors.color.onSurface
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        MText {
                            visible: card.info.look.length > 0
                            value: root._look(card.modelData)
                            styleName: "bodySmall"
                            color: card.active ? Colors.color.onSecondaryContainer : Colors.color.onSurfaceVariant
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onPressed: ring.markPointer()
                        onClicked: root._pick(card.modelData.id)
                    }

                    MFocusRing {
                        id: ring
                        radius: card.radius
                    }
                }
            }
        }
    }

    MField {
        labelKey: "settings.fields.cursorSize"
        MSlider {
            from: 16
            to: 48
            value: Config.design.cursorSize ?? 24
            showValue: true
            onMoved: (v) => Hypr.setCursor(Config.design.cursorTheme ?? "", Math.round(v))
            onCommitted: (v) => ConfigWrite.set("design.cursorSize", Math.round(v))
        }
    }
}
