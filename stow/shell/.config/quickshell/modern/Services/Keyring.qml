// GNOME's login keyring and whether it opens without a password. With
// automatic login nothing types one, so the first app that needs it asks
// at every start. The password only goes to the script's stdin.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    property bool exists: false
    // It has a password. A keyring without one is a text file.
    property bool locked: false
    property bool running: false
    property string errorKey: ""
    property string _secret: ""

    FileView {
        id: file
        path: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/keyrings/login.keyring"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.locked = !String(text() || "").startsWith("[keyring]");
            root.exists = true;
        }
        onLoadFailed: {
            root.locked = false;
            root.exists = false;
        }
    }

    // To open by itself it needs its password; to be locked again, the
    // login password as its new one.
    function setLocked(lock: bool, password: string) {
        if (root.running)
            return;
        root._secret = password;
        root.errorKey = "";
        root.running = true;
        proc.command = lock ? [Paths.script("keyring-open.py"), "--lock"] : [Paths.script("keyring-open.py")];
        proc.stdinEnabled = true;
        proc.running = true;
    }

    Process {
        id: proc
        onStarted: {
            proc.write(root._secret + "\n");
            root._secret = "";
            proc.stdinEnabled = false;
        }
        onExited: (code) => {
            root.running = false;
            root._secret = "";
            root.errorKey = code === 0 ? "" : code === 1 ? "settings.privacy.keyringWrong" : "settings.privacy.keyringFailed";
            file.reload();
        }
    }
}
