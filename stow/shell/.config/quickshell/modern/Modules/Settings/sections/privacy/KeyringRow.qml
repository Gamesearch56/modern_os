import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

// Automatic login leaves GNOME's keyring locked, and the first app that
// needs it asks at every start. On: it opens by itself. Off: it has the
// login password again. Both need a password, so the switch opens a dialog.
RowLayout {
    id: root

    visible: Keyring.exists && (!!(Config.general.autologin) || !Keyring.locked)
    spacing: Tokens.spacing.md

    // What the open dialog is about to do.
    property bool _lock: false

    function closeOverlays(): bool {
        if (!dlg.open)
            return false;
        root._close();
        return true;
    }

    function _close() {
        dlg.open = false;
        pass.text = "";
    }

    function _apply() {
        if (!pass.text.length || Keyring.running)
            return;
        Keyring.setLocked(root._lock, pass.text);
        pass.text = "";
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        MText {
            key: "settings.privacy.keyring"
            styleName: "bodyMedium"
            color: Colors.color.onSurfaceVariant
            Layout.fillWidth: true
        }
        MText {
            key: "settings.privacy.keyringHint"
            styleName: "bodySmall"
            color: Colors.color.onSurfaceVariant
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }
    MSwitch {
        nameKey: "settings.privacy.keyring"
        checked: !Keyring.locked
        enabled: !Keyring.running
        onToggled: (v) => {
            root._lock = !v;
            Keyring.errorKey = "";
            dlg.open = true;
        }
    }

    Connections {
        target: Keyring
        function onLockedChanged() {
            root._close();
        }
    }

    MDialog {
        id: dlg
        parent: Window.window ? Window.window.contentItem : root
        anchors.fill: parent
        titleKey: root._lock ? "settings.privacy.keyringLockTitle" : "settings.privacy.keyring"
        bodyKey: root._lock ? "settings.privacy.keyringLockBody" : "settings.privacy.keyringBody"
        confirmKey: root._lock ? "settings.privacy.keyringLock" : "settings.privacy.keyringOpen"
        cancelKey: "settings.cancel"
        confirmEnabled: pass.text.length > 0 && !Keyring.running
        onConfirmed: root._apply()
        onCancelled: root._close()

        MTextField {
            id: pass
            Layout.fillWidth: true
            placeholderKey: "session.password"
            echoMode: TextInput.Password
            enabled: !Keyring.running
            onAccepted: root._apply()
        }
        MText {
            visible: Keyring.errorKey.length > 0
            key: Keyring.errorKey
            styleName: "bodySmall"
            color: Colors.color.error
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }
    }
}
