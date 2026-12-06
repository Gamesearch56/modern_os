import QtQuick
import QtQuick.Window
import "../../Commons"
import "../../Widgets"
import "../../Services"

// "Open with": the programs for the right-clicked file's type, where its
// context menu stood. The default comes first and says so; a text file
// lists editors, a song players, a picture viewers (files-info.sh apps).
MPopup {
    id: root

    readonly property Item _host: Window.window ? Window.window.contentItem : null

    function _fit(raw: real, size: real, hostSize: real): real {
        const pad = Tokens.spacing.md;
        if (hostSize <= size + pad * 2)
            return pad;
        return Math.min(Math.max(pad, raw), hostSize - size - pad);
    }

    autoPlace: false
    dismissAnywhere: true
    width: Tokens.spacing.xxl * 9
    height: Math.min(column.implicitHeight, Tokens.spacing.xxl * 12) + Tokens.spacing.md * 2
    x: root._fit(Files.menuX, width, root._host ? root._host.width : 0)
    y: root._fit(Files.menuY, height, root._host ? root._host.height : 0)
    onOpenChanged: if (!root.open && FilesInfo.openWithShown) FilesInfo.openWithShown = false

    // Followed, not bound: the popup closes itself, which would end a binding.
    Connections {
        target: FilesInfo
        function onOpenWithShownChanged() { root.open = FilesInfo.openWithShown; }
    }

    Flickable {
        width: parent ? parent.width : 0
        height: Math.min(column.implicitHeight, Tokens.spacing.xxl * 12)
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: column
            width: parent.width
            spacing: Tokens.spacing.sm

            MText {
                width: parent.width
                leftPadding: Tokens.spacing.md
                key: "files.openWith.title"
                styleName: "titleSmall"
                color: Colors.color.onSurfaceVariant
            }

            MLinearProgress {
                width: parent.width
                visible: FilesInfo.appsLoading
                indeterminate: true
            }

            MText {
                width: parent.width
                leftPadding: Tokens.spacing.md
                rightPadding: Tokens.spacing.md
                visible: !FilesInfo.appsLoading && FilesInfo.apps.length === 0
                key: "files.openWith.none"
                styleName: "bodyMedium"
                color: Colors.color.onSurfaceVariant
                wrapMode: Text.Wrap
            }

            Repeater {
                model: FilesInfo.apps
                delegate: MListItem {
                    required property var modelData
                    width: column.width
                    readonly property string _icon: String(modelData.icon || "application-x-executable")
                    iconName: _icon.charAt(0) === "/" ? "" : _icon
                    iconSource: _icon.charAt(0) === "/" ? "file://" + _icon : ""
                    tintIcon: false
                    preferSymbolic: false
                    titleValue: String(modelData.name || modelData.id)
                    subtitleKey: modelData.default ? "files.openWith.default" : ""
                    onClicked: FilesInfo.openWith(String(modelData.id), FilesInfo.appsFor)
                }
            }
        }
    }
}
