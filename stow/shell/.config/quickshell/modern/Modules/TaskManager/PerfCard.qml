import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"

// One part in the Leistung list: name, current figure, a small graph.
Rectangle {
    id: root

    property var cat: ({})
    property bool selected: false
    signal clicked()
    // Up and Down walk the cards (PerfPage picks and focuses the next).
    signal moveRequested(int delta)

    implicitHeight: col.implicitHeight + Tokens.spacing.md * 2
    radius: Tokens.radius.small
    color: root.selected ? Colors.color.secondaryContainer
        : (ma.containsMouse ? Colors.color.surfaceContainerHigh : Colors.color.surfaceContainer)
    border.width: root.activeFocus ? Tokens.stroke.focus : 0
    border.color: Colors.color.primary
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: I18n.t(String(root.cat.titleKey || "")) + " " + String(root.cat.value || "")
    Accessible.selected: root.selected
    Accessible.description: String(root.cat.name || "")
    Accessible.onPressAction: root.clicked()
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.clicked();
            event.accepted = true;
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
            root.moveRequested(event.key === Qt.Key_Down ? 1 : -1);
            event.accepted = true;
        }
    }

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.spacing.md
        spacing: Tokens.spacing.xs

        RowLayout {
            Layout.fillWidth: true
            MText {
                key: String(root.cat.titleKey || "")
                styleName: "titleSmall"
                color: root.selected ? Colors.color.onSecondaryContainer : Colors.color.onSurface
                Layout.fillWidth: true
            }
            MText {
                value: String(root.cat.value || "")
                styleName: "labelMedium"
                familyRole: "monospace"
                color: root.selected ? Colors.color.onSecondaryContainer : Colors.color.onSurfaceVariant
            }
        }
        MLineChart {
            Accessible.ignored: true
            Layout.fillWidth: true
            Layout.preferredHeight: Tokens.spacing.xxl * 1.25
            values: root.cat.hist || []
            values2: root.cat.hist2 || []
            maxValue: Number(root.cat.max) || 0
            showGrid: false
            lineWidth: Tokens.stroke.hairline * 1.5
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
