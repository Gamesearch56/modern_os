import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

// Automatic login leaves GNOME's keyring locked, and the first app that
// needs it asks at every start. Gone once the keyring opens by itself.
RowLayout {
    id: root

    visible: !!(Config.general.autologin) && Keyring.locked
    spacing: Tokens.spacing.md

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
        Keyring.openWithoutPassword(pass.text);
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
    MButton {
        kind: "text"
        key: "settings.privacy.keyringSetup"
        onClicked: {
            Keyring.errorKey = "";
            dlg.open = true;
        }
    }

    Connections {
        target: Keyring
        function onLockedChanged() {
            if (!Keyring.locked)
                root._close();
        }
    }

    MDialog {
        id: dlg
        parent: Window.window ? Window.window.contentItem : root
        anchors.fill: parent
        titleKey: "settings.privacy.keyring"
        bodyKey: "settings.privacy.keyringBody"
        confirmKey: "settings.privacy.keyringOpen"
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
