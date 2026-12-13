// Clipboard history (SUPER + SHIFT + V): every copy is kept by cliphist
// while clipboard.enabled is on, through `wl-paste --watch` here, so
// turning it off in Settings stops it at once. Copies a password manager
// marks as sensitive are never kept (scripts/clipboard.sh).
// Owns: the wl-paste watcher, scripts/clipboard.sh runs. Emits nothing;
// `entries` is the list the panel shows.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    property bool open: false
    // [{ id, kind: "text"|"image", text, thumb }], newest first.
    property var entries: []
    property bool loading: false

    readonly property bool enabled: Config.clipboard.enabled !== false
    readonly property int maxItems: Math.max(10, Number(Config.clipboard.maxItems) || 100)

    IpcHandler {
        target: "clipboard"
        function toggle() { root.toggle(); }
        function open() { root.show(); }
        function hide() { root.hide(); }
    }

    function toggle() {
        if (root.open)
            root.hide();
        else
            root.show();
    }

    function show() {
        root.open = true;
        root.refresh();
    }

    function hide() {
        root.open = false;
    }

    Process {
        id: watcher
        running: root.enabled
        command: ["wl-paste", "--watch", Paths.script("clipboard.sh"), "store", String(root.maxItems)]
        onExited: (code) => {
            if (root.enabled && code !== 0)
                Logger.warn("Clipboard", "wl-paste --watch ended with " + code);
        }
    }

    function refresh() {
        if (lister.running)
            return;
        root.loading = true;
        lister.running = true;
        listGiveUp.restart();
    }

    Timer {
        id: listGiveUp
        interval: Motion.processWatchMs
        onTriggered: {
            if (!lister.running)
                return;
            Logger.warn("Clipboard", "list did not finish, stopping it");
            lister.running = false;
            root.loading = false;
        }
    }

    Process {
        id: lister
        command: [Paths.script("clipboard.sh"), "list", "60"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of this.text.split("\n")) {
                    if (!line.length)
                        continue;
                    try {
                        out.push(JSON.parse(line));
                    } catch (e) {
                        Logger.warn("Clipboard", "bad list line");
                    }
                }
                root.entries = out;
                root.loading = false;
            }
        }
        onExited: root.loading = false
        // A list that never started (or never ends) must not leave the
        // panel waiting with no entries and no empty state.
        onRunningChanged: {
            if (!running)
                root.loading = false;
        }
    }

    // Puts the entry back on the clipboard, then closes the panel so
    // Ctrl+V lands in the window that was in front, with the new copy.
    function copy(id: string) {
        if (copier.running)
            return;
        copier.command = [Paths.script("clipboard.sh"), "copy", String(id)];
        copier.running = true;
    }

    Process {
        id: copier
        stderr: StdioCollector {
            onStreamFinished: {
                const t = this.text.trim();
                if (t.length)
                    Logger.warn("Clipboard", t);
            }
        }
        onExited: code => {
            root.hide();
            if (code !== 0)
                Notifications.toast(I18n.t("clipboard.title"), I18n.t("clipboard.copyFailed"), "");
        }
    }

    function remove(id: string) {
        root.entries = root.entries.filter(e => e.id !== id);
        Quickshell.execDetached([Paths.script("clipboard.sh"), "delete", String(id)]);
    }

    function wipe() {
        root.entries = [];
        Quickshell.execDetached([Paths.script("clipboard.sh"), "wipe"]);
    }
}
