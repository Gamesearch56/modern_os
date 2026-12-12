// Settings → Printers: added printers, printers found on the network and
// USB, adding one by address, and waiting jobs. Adding and removing ask
// for the password (CUPS admin); the default printer is per user.
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"
import "."

Item {
    id: root

    property var managed: null
    property var adding: null
    property bool confirmRemove: false
    readonly property var _managedLive: root.managed ? ((Printers.printers || []).find(p => p.name === root.managed.name) || root.managed) : null
    readonly property bool _addressOk: /^((ipps?|dnssd):\/\/\S+|[A-Za-z0-9][A-Za-z0-9.-]*(:\d+)?|\[[0-9A-Fa-f:]+\](:\d+)?)$/.test(address.text.trim())

    implicitHeight: col.implicitHeight

    Component.onCompleted: {
        Printers.watch(true);
        if (Printers.loaded && Printers.ready)
            Printers.discover();
    }
    Component.onDestruction: Printers.watch(false)

    Connections {
        target: Printers
        function onReadyChanged() {
            if (Printers.ready && !Printers.searched)
                Printers.discover();
        }
        function onLoadedChanged() {
            if (Printers.ready && !Printers.searched)
                Printers.discover();
        }
        function onFinished(op, ok) {
            if (!ok)
                return;
            if (op === "add") {
                root.adding = null;
                address.text = "";
            } else if (op === "remove") {
                root.confirmRemove = false;
                root.managed = null;
            } else if (op === "setup") {
                Printers.discover();
            }
        }
    }

    ColumnLayout {
        id: col
        width: parent.width
        spacing: Tokens.spacing.lg

        MLinearProgress {
            visible: !Printers.loaded
            Layout.fillWidth: true
            indeterminate: true
        }

        // No CUPS yet (installed before printing came), or it is off.
        Item {
            visible: Printers.loaded && !Printers.ready
            Layout.fillWidth: true
            Layout.preferredHeight: Tokens.spacing.xxl * 6
            MEmptyState {
                anchors.fill: parent
                iconName: "printer"
                titleKey: Printers.cups ? "printers.serviceOff" : "printers.noService"
                hintKey: "printers.setupHint"
                actionKey: Printers.busyOp === "setup" ? "printers.settingUp" : "printers.setup"
                onActionClicked: {
                    if (!Printers.busy)
                        Printers.setup();
                }
            }
        }

        ColumnLayout {
            visible: Printers.loaded && Printers.ready
            Layout.fillWidth: true
            spacing: Tokens.spacing.lg

            MHint {
                Layout.fillWidth: true
                key: "printers.hint"
            }

            MSectionHeader {
                key: "printers.yours"
            }
            PrinterList {
                Layout.fillWidth: true
                rows: Printers.printers
                emptyKey: "printers.emptyYours"
                emptyHintKey: "printers.emptyYoursHint"
                onPicked: (p) => {
                    Printers.clearError();
                    root.managed = p;
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.xl
                spacing: Tokens.spacing.md
                MText {
                    key: "printers.available"
                    styleName: "titleSmall"
                    color: Colors.color.onSurfaceVariant
                    Layout.fillWidth: true
                }
                MIconButton {
                    iconName: "view-refresh"
                    key: "settings.refresh"
                    iconSize: Tokens.icon.sm
                    busy: Printers.searching
                    enabled: !Printers.searching
                    onClicked: Printers.discover()
                }
            }
            PrinterList {
                Layout.fillWidth: true
                rows: Printers.found
                found: true
                scanning: Printers.searching
                emptyKey: "printers.emptyFound"
                emptyHintKey: "printers.emptyFoundHint"
                onPicked: (p) => {
                    Printers.clearError();
                    root.adding = p;
                }
            }

            MField {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.md
                labelKey: "printers.byAddress"
                hintKey: "printers.byAddressHint"
                RowLayout {
                    spacing: Tokens.spacing.sm
                    MTextField {
                        id: address
                        Layout.fillWidth: true
                        placeholderKey: "printers.addressPlaceholder"
                        maximumLength: 300
                        onAccepted: {
                            if (root._addressOk && !Printers.busy)
                                Printers.addAddress(address.text);
                        }
                    }
                    MButton {
                        kind: "tonal"
                        key: "printers.add"
                        busy: Printers.busyOp === "add" && root.adding === null
                        enabled: root._addressOk && !Printers.busy
                        onClicked: Printers.addAddress(address.text)
                    }
                }
            }

            MSectionHeader {
                visible: (Printers.jobs || []).length > 0
                key: "printers.jobs"
                topMargin: Tokens.spacing.xl
            }
            JobList {
                visible: (Printers.jobs || []).length > 0
                Layout.fillWidth: true
            }
        }

        // Any failure here: the reason, and Report a problem with the
        // print logs (printing.txt) already attached.
        RowLayout {
            visible: Printers.errorKey.length > 0 && root.managed === null && root.adding === null
            Layout.fillWidth: true
            spacing: Tokens.spacing.sm
            MText {
                Layout.fillWidth: true
                key: Printers.errorKey
                styleName: "bodySmall"
                color: Colors.color.error
                wrapMode: Text.WordWrap
            }
            MButton {
                kind: "text"
                key: "printers.report"
                onClicked: Printers.report()
            }
        }
    }

    MDialog {
        parent: Window.window ? Window.window.contentItem : root
        anchors.fill: parent
        open: root.managed !== null && !root.confirmRemove
        titleValue: Printers.printerLabel(root._managedLive)
        bodyKey: "printers.manageBody"
        bodyParams: ({ address: root._managedLive ? String(root._managedLive.uri || "") : "" })
        confirmKey: "printers.makeDefault"
        confirmEnabled: !Printers.busy && root._managedLive !== null && root._managedLive.name !== Printers.defaultName
        busy: Printers.busyOp === "default"
        cancelKey: "printers.close"
        destructiveKey: "printers.remove"
        onConfirmed: Printers.setDefault(String(root.managed.name))
        onCancelled: root.managed = null
        onDestructiveClicked: root.confirmRemove = true

        MButton {
            kind: "outlined"
            iconName: "document-print"
            key: "printers.testPage"
            busy: Printers.busyOp === "test"
            enabled: !Printers.busy
            onClicked: Printers.testPage(String(root.managed.name))
        }
        RowLayout {
            visible: Printers.errorKey.length > 0
            Layout.fillWidth: true
            MText {
                Layout.fillWidth: true
                key: Printers.errorKey
                styleName: "bodySmall"
                color: Colors.color.error
                wrapMode: Text.WordWrap
            }
            MButton {
                kind: "text"
                key: "printers.report"
                onClicked: Printers.report()
            }
        }
    }

    MDialog {
        parent: Window.window ? Window.window.contentItem : root
        anchors.fill: parent
        open: root.confirmRemove
        titleKey: "printers.removeTitle"
        bodyKey: "printers.removeBody"
        bodyParams: ({ name: Printers.printerLabel(root.managed) })
        confirmKey: "printers.remove"
        destructive: true
        busy: Printers.busyOp === "remove"
        confirmEnabled: !Printers.busy
        onConfirmed: Printers.remove(String(root.managed.name))
        onCancelled: root.confirmRemove = false
    }

    MDialog {
        parent: Window.window ? Window.window.contentItem : root
        anchors.fill: parent
        open: root.adding !== null
        titleValue: root.adding ? String(root.adding.info || root.adding.name) : ""
        bodyKey: "printers.addBody"
        confirmKey: "printers.add"
        busy: Printers.busyOp === "add"
        busyKey: "printers.adding"
        confirmEnabled: !Printers.busy
        onConfirmed: Printers.add(String(root.adding.name), String(root.adding.uri), String(root.adding.info || root.adding.name))
        onCancelled: root.adding = null

        MText {
            visible: Printers.errorKey.length > 0
            Layout.fillWidth: true
            key: Printers.errorKey
            styleName: "bodySmall"
            color: Colors.color.error
            wrapMode: Text.WordWrap
        }
    }
}
