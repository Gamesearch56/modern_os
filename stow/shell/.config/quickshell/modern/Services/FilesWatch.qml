pragma Singleton
// When something else writes into the open folder, re-list it. Our own
// pack/unpack already calls refresh; this catches extracts and drops
// that land while the window is open.
import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    readonly property bool active: Files.open && Files.place === "folder"
        && String(Files.path || "").charAt(0) === "/"
    readonly property string folder: root.active ? String(Files.path) : ""
    property bool _pending: false

    function _kick() {
        if (!root.active)
            return;
        if (Files.busy || FilesZip.busy) {
            root._pending = true;
            return;
        }
        debounce.restart();
    }

    function _flush() {
        if (!root.active) {
            root._pending = false;
            return;
        }
        if (Files.busy || FilesZip.busy) {
            root._pending = true;
            return;
        }
        root._pending = false;
        Files.refresh();
    }

    Timer {
        id: debounce
        interval: Motion.shortMs
        onTriggered: root._flush()
    }

    Process {
        id: watch
        running: root.folder.length > 0
        command: root.folder.length > 0
            ? ["inotifywait", "-m", "-q", "-e", "close_write,moved_to,moved_from,create,delete",
               "--format", "%e", root.folder]
            : ["true"]
        stdout: SplitParser {
            onRead: (line) => root._kick()
        }
    }

    Connections {
        target: Files
        function onBusyChanged() {
            if (!Files.busy && root._pending)
                root._kick();
        }
        function onPathChanged() {
            root._pending = false;
            debounce.stop();
        }
        function onPlaceChanged() {
            root._pending = false;
            debounce.stop();
        }
        function onOpenChanged() {
            if (!Files.open) {
                root._pending = false;
                debounce.stop();
            }
        }
    }

    Connections {
        target: FilesZip
        function onBusyChanged() {
            if (!FilesZip.busy && root._pending)
                root._kick();
        }
    }
}
