import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

RowLayout {
    id: root

    property var info: ({})

    readonly property string pkgName: String(info && info.name || Store.detailName)
    readonly property bool on: !!(info && info.installed)
    readonly property string iconName: Store.iconForPkg(root.pkgName)
    readonly property bool update: Store.hasUpdate(root.pkgName)
    // A web app (webapp-*): a browser window, not a package.
    readonly property bool web: String(root.info && root.info.repo || "") === "web"
    readonly property bool adminKnown: Passwd.groups.length > 0
    readonly property var _ids: root.info && root.info.desktop ? root.info.desktop : []
    // The launcher entry this package installed; empty for a library.
    readonly property string _appId: root.on ? Store.dockIdFor(root.pkgName, root._ids) : ""

    spacing: Tokens.spacing.lg
    Layout.fillWidth: true

    Rectangle {
        Layout.preferredWidth: Tokens.spacing.xxl * 3
        Layout.preferredHeight: Tokens.spacing.xxl * 3
        radius: Tokens.radius.medium
        color: Colors.color.surfaceContainerHighest

        MIcon {
            anchors.centerIn: parent
            name: root.iconName
            size: Tokens.icon.lg * 2
            tint: root.iconName.indexOf("-symbolic") !== -1
            preferSymbolic: root.iconName.indexOf("-symbolic") !== -1
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.xs

        MText {
            value: Store.titleFor(root.pkgName)
            styleName: "headlineSmall"
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
        RowLayout {
            spacing: Tokens.spacing.sm
            MChip {
                value: String(root.info.repo || "")
                visible: String(root.info.repo || "").length > 0 && !root.web
                interactive: false
            }
            MChip {
                key: root.web ? "store.webApp" : "store.official"
                interactive: false
            }
            MChip {
                key: "store.updateAvailable"
                visible: root.update
                checked: true
                interactive: false
            }
        }
        MHint {
            visible: root.adminKnown && !Store.canMutate
            key: "store.adminOnly"
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.sm
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignVCenter
        spacing: Tokens.spacing.sm

        PkgAction {
            pkgName: root.pkgName
            installed: root.on
            removable: false
        }
        MButton {
            visible: root._appId.length > 0
            kind: "filled"
            iconName: "media-playback-start"
            key: "store.open"
            // Spins from the click until the app's window is there.
            busy: AppLaunch.ids.indexOf(root._appId.replace(/\.desktop$/i, "")) >= 0
            enabled: !busy
            onClicked: {
                AppLaunch.note(root._appId, "store");
                // As the dock: a running app comes forward, else it starts.
                if (!Hypr.raiseDesktopOrLaunch(root._appId, Apps._entryById(root._appId)))
                    Apps.launchId(root._appId);
            }
        }
        DockAction {
            installed: root.on
            pkgName: root.pkgName
            desktopIds: root._ids
        }
        // Remove is a trash button, last; install and update stay
        // labelled (PkgAction without removable) and come first.
        MIconButton {
            visible: root.on && Store.canMutate && !Store.isSystem(root.pkgName)
            iconName: "user-trash"
            key: "store.remove"
            glyphColor: Colors.color.error
            layerColor: Colors.color.error
            enabled: Store.mutating.length === 0
            onClicked: Store.requestRemove(root.pkgName)
        }
    }
}
