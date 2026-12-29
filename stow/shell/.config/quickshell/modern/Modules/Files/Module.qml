// ModernOS File Manager. The window only composes the panes.
import Quickshell
import QtQuick
import QtQuick.Layouts as Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

Scope {
    id: mod
    property var _fileBus: FilesBus
    // Keeps the FilesWatch singleton alive while the window is open.
    readonly property bool _folderWatch: FilesWatch.active
    // A fast folder should not flash a bar. Show it only once the work
    // has already outlasted a normal listing.
    Activity { id: activity }

    LazyLoader {
        active: Files.open

        FloatingWindow {
            id: win
            visible: Files.open
            title: "modern.files"
            color: "transparent"
            implicitWidth: Tokens.window.filesWidth
            implicitHeight: Tokens.window.filesHeight
            // Super+Q kills the toplevel; clear open so Super+E recreates it.
            onVisibleChanged: if (!visible) Files.hide()

            MWindowShell {
                anchors.fill: parent
                titleKey: FilesChoose.active ? FilesChoose.headingKey : "files.title"; iconName: "modern-files-symbolic"
                trailingFill: true
                onClosed: Files.hide()

                trailing: Toolbar { loading: activity.slow }

                Layouts.RowLayout {
                    enabled: !Files.covered
                    anchors.fill: parent
                    spacing: Tokens.spacing.md

                    MPane {
                        // Less room for the places in a narrow window; a very
                        // narrow one leaves them out (the path field still works).
                        visible: parent.width >= Tokens.spacing.xxl * 14
                        Layouts.Layout.preferredWidth: Math.min(Tokens.window.filesPlaces,
                            Math.max(Tokens.spacing.xxl * 6, parent.width * 0.3))
                        Layouts.Layout.fillHeight: true

                        Places {
                            id: places
                            anchors.fill: parent
                        }
                    }

                    Item {
                        Layouts.Layout.fillWidth: true
                        Layouts.Layout.fillHeight: true

                        TabStrip {
                            id: tabs
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                        }
                        Breadcrumb {
                            id: crumbs
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: tabs.bottom
                            anchors.topMargin: crumbs._shown && tabs.visible ? Tokens.spacing.sm : 0
                            height: crumbs._shown ? Tokens.spacing.xxl : 0
                        }
                        Item {
                            id: body
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: crumbs.bottom
                            anchors.topMargin: Tokens.spacing.lg
                            anchors.bottom: parent.bottom

                            SearchHead {
                                id: searchHead
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                            }

                            FileGrid {
                                id: fileGrid
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: searchHead.bottom
                                anchors.topMargin: FilesSearch.active ? Tokens.spacing.md / 2 : 0
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: choose.reserve
                                visible: Files.view === "grid"
                            }
                            List {
                                id: fileList
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: searchHead.bottom
                                anchors.topMargin: FilesSearch.active ? Tokens.spacing.md / 2 : 0
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: choose.reserve
                                visible: Files.view === "list"
                            }
                            ChooseBar {
                                id: choose
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                            }
                            MText {
                                anchors.centerIn: parent
                                enabled: false
                                key: Files.place === "network" ? "files.networkEmpty" : Files.place === "favorites" ? "files.favoritesEmpty" : Files.place === "recent" ? "files.recentEmpty" : Files.place === "trash" ? "files.trashEmpty" : "files.emptyDir"
                                visible: !Files.busy && !FilesSearch.running && !FilesSearch.active && (
                                    (Files.place === "folder" && (Files.entries || []).length === 0)
                                    || (Files.place === "network" && FilesNet.rows().length === 0)
                                    || (Files.place === "favorites" && FilesPlaces.favoriteRows(Config.files.favorites).length === 0)
                                    || (Files.place === "recent" && (FilesPlaces.recent || []).length === 0)
                                    || (Files.place === "trash" && !FilesTrash.busy && (FilesTrash.items || []).length === 0)
                                )
                            }
                        }
                    }
                }
            }

            ProgressCard {}
            Shortcuts { places: places }
            ArrowKeys {
                rows: Files.view === "grid" ? fileGrid.rows : fileList.rows
                columns: Files.view === "grid" ? fileGrid.columns : 1; view: Files.view === "grid" ? fileGrid : fileList
            }
            // Release, not press: navigating while this grab is held drops the next click.
            // Do not use a full-window MouseArea — it forces the arrow cursor.
            TapHandler {
                parent: win.contentItem
                acceptedButtons: Qt.BackButton
                onPressedChanged: if (pressed) FilesHistory.sideAt = Date.now(); else Qt.callLater(() => FilesHistory.sideStep(true))
            }
            TapHandler {
                parent: win.contentItem
                acceptedButtons: Qt.ForwardButton
                onPressedChanged: if (pressed) FilesHistory.sideAt = Date.now(); else Qt.callLater(() => FilesHistory.sideStep(false))
            }
            ContextMenu {}
            OpenWithMenu {}
            Properties {}
            Dialogs {}
        }
    }

    function _mouseNav(): bool {
        return Files.open && !Files.propertiesOpen && !Files.confirming && !Files.naming && !FilesConflict.open
            && !Files.covered && Storage.confirmWhere !== "files";
    }
}
