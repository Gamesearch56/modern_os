pragma Singleton
// While a game window is open, use the performance power profile and
// quiet notifications. Both go back when the last game closes. A missing
// powerprofilesctl only skips the profile.
import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    property bool _session: false
    property bool _heldDnd: false
    property bool _setProfile: false
    property string _prevProfile: ""
    property int _gen: 0
    property int _readGen: 0

    property bool playing: false
    // A binding that returns the bool directly was assigned undefined
    // while the window list was still coming up, which broke the session.
    readonly property int _watch: {
        void Hypr.toplevelList;
        void Config.generation;
        void Hypr.focusedToplevel;
        Qt.callLater(root._apply);
        const list = Hypr.toplevelList;
        return list ? list.length : 0;
    }

    function _apply() {
        let on = false;
        const focused = GameMatch.openName(Hypr.focusedToplevel);
        if (focused && focused.length) {
            on = true;
        } else {
            const list = Hypr.toplevelList || [];
            for (let i = 0; i < list.length; i++) {
                if (GameMatch.isGame(list[i])) {
                    on = true;
                    break;
                }
            }
        }
        if (on !== root.playing)
            root.playing = on;
    }

    onPlayingChanged: hold.restart()
    Component.onCompleted: hold.restart()

    Connections {
        target: Notifications
        function onDndChanged() {
            if (root._session && root._heldDnd && !Notifications.dnd)
                root._heldDnd = false;
        }
    }

    Timer {
        id: hold
        interval: 400
        repeat: false
        onTriggered: root._sync()
    }

    function _sync() {
        if (root.playing) {
            if (root._session)
                return;
            root._session = true;
            if (!Notifications.dnd) {
                Notifications.dnd = true;
                root._heldDnd = true;
            }
            root._readGen = ++root._gen;
            getProc.running = false;
            Qt.callLater(() => { getProc.running = true; });
            return;
        }
        if (!root._session)
            return;
        root._session = false;
        root._gen++;
        if (root._heldDnd) {
            Notifications.dnd = false;
            root._heldDnd = false;
        }
        if (root._setProfile && root._prevProfile.length)
            Quickshell.execDetached(["powerprofilesctl", "set", root._prevProfile]);
        root._setProfile = false;
        root._prevProfile = "";
    }

    function _gotProfile(text: string) {
        if (root._readGen !== root._gen || !root._session)
            return;
        const cur = String(text || "").trim();
        if (!cur.length || cur === "performance")
            return;
        root._prevProfile = cur;
        root._setProfile = true;
        Quickshell.execDetached(["powerprofilesctl", "set", "performance"]);
    }

    Process {
        id: getProc
        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: root._gotProfile(this.text)
        }
    }
}
