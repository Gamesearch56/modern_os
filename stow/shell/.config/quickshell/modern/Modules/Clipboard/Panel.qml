import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

// The clipboard card: search, the entries (text lines and picture
// previews), and "Clear all". Clicking outside closes it.
Item {
    id: root

    signal closed()

    property string query: ""
    property int currentIndex: 0

    readonly property var shown: {
        const q = root.query.trim().toLowerCase();
        if (!q.length)
            return Clipboard.entries;
        return Clipboard.entries.filter(e => e.kind === "text" && String(e.text).toLowerCase().indexOf(q) !== -1);
    }
    onShownChanged: root.currentIndex = Math.min(root.currentIndex, Math.max(0, root.shown.length - 1))

    function focusSearch() {
        search.forceActiveFocus();
    }

    function removeCurrent() {
        const e = root.shown[root.currentIndex];
        if (e)
            Clipboard.remove(e.id);
    }

    function _pick(i: int) {
        root.currentIndex = Math.max(0, Math.min(root.shown.length - 1, i));
        list.positionViewAtIndex(root.currentIndex, ListView.Contain);
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.closed()
    }

    MPanelSurface {
        id: card
        width: Math.min(Tokens.spacing.xxl * 16, parent.width - Tokens.spacing.xl * 2)
        height: Math.min(Tokens.spacing.xxl * 16, parent.height - Tokens.spacing.xl * 2)
        anchors.centerIn: parent
        scale: Motion.overlayScale(Clipboard.open)
        Accessible.role: Accessible.Dialog
        Accessible.name: I18n.t("clipboard.title")

        Behavior on scale {
            enabled: Motion.overlaysZoom
            NumberAnimation {
                duration: Motion.mediumMs
                easing.bezierCurve: Motion.easingEmphasizedDecelerate
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {}
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Tokens.spacing.md
            spacing: Tokens.spacing.sm

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.sm

                MText {
                    key: "clipboard.title"
                    styleName: "titleMedium"
                    color: Colors.color.onSurface
                    Layout.fillWidth: true
                }
                MButton {
                    kind: "text"
                    key: "clipboard.clearAll"
                    visible: Clipboard.entries.length > 0
                    onClicked: Clipboard.wipe()
                }
                MIconButton {
                    iconName: "window-close-symbolic"
                    key: "clipboard.close"
                    close: true
                    tip: true
                    onClicked: root.closed()
                }
            }

            MSearchField {
                id: search
                Layout.fillWidth: true
                placeholderKey: "clipboard.search"
                visible: Clipboard.enabled
                onTextEdited: root.query = text
                onUpPressed: root._pick(root.currentIndex - 1)
                onDownPressed: root._pick(root.currentIndex + 1)
                onAccepted: {
                    const e = root.shown[root.currentIndex];
                    if (e)
                        Clipboard.copy(e.id);
                }
                onEscaped: root.closed()
            }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.shown.length > 0
                clip: true
                spacing: Tokens.spacing.sm
                boundsBehavior: Flickable.StopAtBounds
                model: root.shown
                currentIndex: root.currentIndex
                Accessible.role: Accessible.List
                Accessible.name: I18n.t("clipboard.title")

                delegate: Entry {
                    required property var modelData
                    required property int index
                    width: list.width
                    entry: modelData
                    selected: index === root.currentIndex
                    onPicked: root.currentIndex = index
                    onCopied: Clipboard.copy(modelData.id)
                    onRemoved: Clipboard.remove(modelData.id)
                }
            }

            MEmptyState {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.shown.length === 0 && !Clipboard.loading
                iconName: Clipboard.enabled ? "edit-paste-symbolic" : "edit-clear-all-symbolic"
                titleKey: !Clipboard.enabled ? "clipboard.off"
                    : (root.query.length ? "clipboard.noMatch" : "clipboard.empty")
                hintKey: !Clipboard.enabled ? "clipboard.offHint" : (root.query.length ? "" : "clipboard.emptyHint")
                actionKey: !Clipboard.enabled ? "clipboard.turnOn" : ""
                onActionClicked: ConfigWrite.set("clipboard.enabled", true)
            }

            // While the list loads, the title and search stay at the top.
            Item {
                Layout.fillHeight: true
                visible: !list.visible && Clipboard.loading
            }

            MText {
                Layout.fillWidth: true
                visible: root.shown.length > 0
                key: "clipboard.keys"
                styleName: "bodySmall"
                color: Colors.color.onSurfaceVariant
                wrapMode: Text.WordWrap
            }
        }
    }
}
