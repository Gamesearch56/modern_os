import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "."

Item {
    id: root

    property var pending: null
    property var pendingRestore: null
    property bool pendingSetup: false
    property bool pendingClear: false

    implicitHeight: col.implicitHeight

    Component.onCompleted: Snapshots.watching = true
    Component.onDestruction: Snapshots.watching = false

    Connections {
        target: Store
        function onOpenChanged() {
            if (!Store.open)
                Snapshots.refresh();
        }
        function onLastNameChanged() {
            if (String(Store.lastName) === "snapper")
                Snapshots.refresh();
        }
    }

    Connections {
        target: Snapshots
        function onRestoreFinished() {
            Power.reboot();
        }
    }

    readonly property string _emptyKey: {
        if (Snapshots.status === "unconfigured")
            return "settings.backup.unconfigured";
        if (Snapshots.status === "missing")
            return "settings.backup.missing";
        if (Snapshots.status === "unsupported")
            return "settings.backup.unsupported";
        return "settings.snapshotEmpty";
    }

    ColumnLayout {
        id: col
        width: parent.width
        spacing: Tokens.spacing.lg
        enabled: Passwd.canManage

        Status {
            Layout.fillWidth: true
            onSetupRequested: {
                if (Passwd.canManage)
                    root.pendingSetup = true;
            }
        }

        MHint {
            visible: !Passwd.canManage
            key: "settings.systemAdminOnly"
            Layout.fillWidth: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.xs
            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.md
                MText {
                    key: "settings.fields.preUpdateSnapshot"
                    styleName: "bodyMedium"
                    color: Colors.color.onSurfaceVariant
                    Layout.fillWidth: true
                }
                MSwitch {
                    checked: Config.backup.preUpdateSnapshot
                    onToggled: (v) => ConfigWrite.set("backup.preUpdateSnapshot", v)
                }
            }
            MHint {
                key: "settings.hints.preUpdateSnapshot"
                Layout.fillWidth: true
            }
        }

        Keep {
            Layout.fillWidth: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.xxl
            spacing: Tokens.spacing.xl

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.md
                MText {
                    key: "settings.backup.snapshots"
                    styleName: "titleSmall"
                    color: Colors.color.onSurfaceVariant
                    Layout.fillWidth: true
                }
                MIconButton {
                    iconName: "view-refresh"
                    key: "settings.refresh"
                    iconSize: Tokens.icon.sm
                    enabled: !Snapshots.running
                    onClicked: Snapshots.refresh()
                }
                MButton {
                    kind: "outlined"
                    key: "settings.backup.clearAll"
                    enabled: Snapshots.ready && !Snapshots.running
                        && Snapshots.items.length > 0
                    onClicked: root.pendingClear = true
                }
                MButton {
                    kind: "filled"
                    key: "settings.backup.create"
                    enabled: Snapshots.ready && !Snapshots.running
                    onClicked: Snapshots.create()
                }
            }

            MLinearProgress {
                visible: Snapshots.running
                Layout.fillWidth: true
                indeterminate: true
            }
            MText {
                visible: Snapshots.step.length > 0
                value: Snapshots.step
                styleName: "bodySmall"
                color: Colors.color.onSurfaceVariant
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }
            MText {
                visible: Snapshots.error.length > 0 && !Snapshots.running
                value: Snapshots.error
                styleName: "bodySmall"
                color: Colors.color.error
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
            }

            Repeater {
                model: Snapshots.items.length
                SnapshotCard {
                    required property int index
                    snap: Snapshots.items[index]
                    onRequestDelete: (s) => root.pending = s
                    onRequestRestore: (s) => root.pendingRestore = s
                }
            }
            MEmptyState {
                visible: Snapshots.items.length === 0 && !Snapshots.running
                    && Snapshots.status !== "unknown"
                Layout.fillWidth: true
                Layout.preferredHeight: Tokens.spacing.xxl * 4
                iconName: "document-save"
                titleKey: Snapshots.ready ? "settings.snapshotEmpty" : root._emptyKey
            }
        }
    }

    MDialog {
        parent: Window.window ? Window.window.contentItem : root
        anchors.fill: parent
        open: root.pending !== null
        titleKey: "settings.backup.deleteTitle"
        bodyKey: "settings.backup.deleteBody"
        bodyParams: ({
            n: root.pending ? String(root.pending.number || "") : "",
            date: root.pending ? Snapshots.formatWhen(root.pending.date || "") : ""
        })
        confirmKey: "settings.snapshotDelete"
        cancelKey: "powerMenu.cancel"
        destructive: true
        onConfirmed: {
            if (root.pending)
                Snapshots.remove(root.pending.number);
            root.pending = null;
        }
        onCancelled: root.pending = null
    }

    MDialog {
        parent: Window.window ? Window.window.contentItem : root
        anchors.fill: parent
        open: root.pendingRestore !== null
        wide: true
        titleKey: "settings.backup.restoreTitle"
        bodyKey: "settings.backup.restoreBody"
        bodyParams: ({
            n: root.pendingRestore ? String(root.pendingRestore.number || "") : "",
            date: root.pendingRestore ? Snapshots.formatWhen(root.pendingRestore.date || "") : ""
        })
        confirmKey: "settings.backup.restoreConfirm"
        cancelKey: "powerMenu.cancel"
        destructive: true
        onConfirmed: {
            if (root.pendingRestore)
                Snapshots.restore(root.pendingRestore.number);
            root.pendingRestore = null;
        }
        onCancelled: root.pendingRestore = null
    }

    MDialog {
        parent: Window.window ? Window.window.contentItem : root
        anchors.fill: parent
        open: root.pendingSetup
        titleKey: "settings.backup.setupTitle"
        bodyKey: "settings.backup.setupBody"
        confirmKey: "settings.backup.setup"
        cancelKey: "powerMenu.cancel"
        onConfirmed: {
            Snapshots.setupRoot();
            root.pendingSetup = false;
        }
        onCancelled: root.pendingSetup = false
    }

    MDialog {
        parent: Window.window ? Window.window.contentItem : root
        anchors.fill: parent
        open: root.pendingClear
        titleKey: "settings.backup.clearTitle"
        bodyKey: "settings.backup.clearBody"
        confirmKey: "settings.backup.clearAll"
        cancelKey: "powerMenu.cancel"
        destructive: true
        onConfirmed: {
            Snapshots.clearAll();
            root.pendingClear = false;
        }
        onCancelled: root.pendingClear = false
    }
}
