// What the launcher's typed searches read from outside the shell: the
// emoji list (Unicode's emoji-test.txt, package unicode-emoji) and file
// names in the home folder (scripts/launcher-files.sh, a second at most).
// Opening a found file or web page also happens here.
// Owns: those two reads, xdg-open and files-open.sh for launcher rows.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"
import "launcherFind.js" as Find

Singleton {
    id: root

    // [{ emoji, name, group }], read once on first use.
    property var emoji: []
    property bool _emojiWanted: false
    // emoji-test.txt is not on this computer (an older install).
    property bool emojiMissing: false
    readonly property bool emojiInstalling: emojiInstall.running

    // The last finished file search: its query and [{ dir, path }].
    property string fileQuery: ""
    property var files: []
    property string _pending: ""

    function wantEmoji() {
        root._emojiWanted = true;
    }

    FileView {
        id: emojiFile
        path: root._emojiWanted ? "/usr/share/unicode/emoji/emoji-test.txt" : ""
        printErrors: false
        onLoaded: {
            root.emojiMissing = false;
            root.emoji = Find.parseEmoji(text());
        }
        onLoadFailed: {
            root.emojiMissing = true;
            Logger.warn("LauncherSources", "emoji-test.txt missing (package unicode-emoji)");
        }
    }

    // Installs the emoji list; pkexec asks for the password.
    function installEmoji() {
        if (!emojiInstall.running)
            emojiInstall.running = true;
    }

    Process {
        id: emojiInstall
        command: [Paths.script("pkg-mutate.sh"), "install", "unicode-emoji"]
        onExited: code => {
            if (code === 0)
                emojiFile.reload();
            else
                Logger.warn("LauncherSources", "installing unicode-emoji failed: " + code);
        }
    }

    // Debounced: typing "report" runs one search, not six.
    function findFiles(query: string) {
        const q = String(query || "").trim();
        if (q === root._pending)
            return;
        root._pending = q;
        if (q.length < 2) {
            root.fileQuery = q;
            root.files = [];
            wait.stop();
            return;
        }
        wait.restart();
    }

    Timer {
        id: wait
        interval: Motion.durationMedium
        onTriggered: {
            if (search.running)
                search.running = false;
            search.query = root._pending;
            search.running = true;
        }
    }

    Process {
        id: search
        property string query: ""
        command: [Paths.script("launcher-files.sh"), query, "8"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (search.query !== root._pending)
                    return;
                root.files = this.text.split("\n").filter(l => l.length > 2).map(l => ({
                    dir: l.charAt(0) === "d",
                    path: l.slice(2)
                }));
                root.fileQuery = search.query;
            }
        }
    }

    function openFile(path: string) {
        Quickshell.execDetached([Paths.script("files-open.sh"), String(path)]);
    }

    function openWeb(template: string, query: string) {
        Quickshell.execDetached(["xdg-open", Find.webUrl(template, query)]);
    }
}
