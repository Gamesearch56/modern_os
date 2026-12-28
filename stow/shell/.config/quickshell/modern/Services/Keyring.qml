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
    // It asks for a password: neither modern-open.key opens it, nor is it
    // still a text file without one.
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
        onLoaded: root.refresh()
        onLoadFailed: root.refresh()
    }

    readonly property string _folder: String(file.path).replace(/\/[^\/]*$/, "")

    property bool _again: false

    function refresh() {
        root._again = state.running;
        state.running = true;
    }

    Process {
        id: state
        command: ["sh", "-c", 'cd "$1" 2>/dev/null && [ -f login.keyring ] || exit 2; [ -e modern-open.key ] || [ "$(head -c 9 login.keyring | tr -d "\\0")" = "[keyring]" ]', "_", root._folder]
        onExited: (code) => {
            root.exists = code !== 2;
            root.locked = code === 1;
            if (root._again)
                Qt.callLater(root.refresh);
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
            root.errorKey = code === 0 ? "" : code === 1 ? "settings.privacy.keyringWrong" : code === 3 ? "settings.privacy.keyringUpdate" : "settings.privacy.keyringFailed";
            root.refresh();
        }
    }
}
