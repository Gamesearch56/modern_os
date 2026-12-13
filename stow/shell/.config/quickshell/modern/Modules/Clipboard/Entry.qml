import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"

// One clipboard entry on its own tile: up to three lines of text, or the
// picture with what it is (format, size in pixels, file size), and a
// button to forget it. Click or Enter copies it.
Item {
    id: root

    property var entry: ({})
    property bool selected: false

    signal picked()
    signal copied()
    signal removed()

    readonly property bool _image: root.entry.kind === "image" && String(root.entry.thumb || "").length > 0
    // "PNG · 1920 × 1080 · 1.2 MiB", leaving out what cliphist didn't say.
    readonly property string _details: {
        const e = root.entry;
        const parts = [];
        if (e.format)
            parts.push(e.format);
        if (e.width && e.height)
            parts.push(e.width + " × " + e.height);
        if (e.size)
            parts.push(e.size);
        return parts.join(" · ");
    }

    implicitHeight: row.implicitHeight + Tokens.spacing.md * 2
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root._image ? (I18n.t("clipboard.picture") + " " + root._details) : String(root.entry.text || "")
    Accessible.description: I18n.t("clipboard.copyHint")
    Accessible.onPressAction: root.copied()
    Keys.onReturnPressed: root.copied()
    Keys.onEnterPressed: root.copied()

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radius.medium
        color: root.selected || root.activeFocus ? Colors.color.secondaryContainer : Colors.color.surfaceContainerHigh
    }
    Rectangle {
        anchors.fill: parent
        radius: Tokens.radius.medium
        color: Colors.color.onSurface
        opacity: Chrome.stateLayer(ma.containsMouse, ma.pressed)
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: root.picked()
        onClicked: root.copied()
    }

    RowLayout {
        id: row
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Tokens.spacing.md
        anchors.rightMargin: Tokens.spacing.sm
        spacing: Tokens.spacing.md

        // The picture on a backdrop, so dark or see-through ones still show.
        Rectangle {
            visible: root._image
            Layout.preferredHeight: Tokens.spacing.xxl * 2
            Layout.preferredWidth: Tokens.spacing.xxl * 3
            radius: Tokens.radius.small
            color: Colors.color.surfaceContainerHighest
            clip: true

            Image {
                anchors.fill: parent
                anchors.margins: Tokens.spacing.xxs
                source: root._image ? "file://" + root.entry.thumb : ""
                sourceSize.height: Tokens.spacing.xxl * 4
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
        }

        ColumnLayout {
            visible: root._image
            Layout.fillWidth: true
            spacing: Tokens.spacing.xxs

            MText {
                key: "clipboard.picture"
                styleName: "bodyLarge"
                color: Colors.color.onSurface
                Layout.fillWidth: true
            }
            MText {
                visible: root._details.length > 0
                value: root._details
                styleName: "bodySmall"
                color: Colors.color.onSurfaceVariant
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        MText {
            visible: !root._image
            Layout.fillWidth: true
            value: String(root.entry.text || "")
            styleName: "bodyMedium"
            color: Colors.color.onSurface
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 3
            elide: Text.ElideRight
        }

        MIconButton {
            iconName: "edit-delete-symbolic"
            key: "clipboard.remove"
            tip: true
            tabFocus: false
            size: Tokens.icon.md + Tokens.spacing.sm
            iconSize: Tokens.icon.sm
            onClicked: root.removed()
        }
    }
}
