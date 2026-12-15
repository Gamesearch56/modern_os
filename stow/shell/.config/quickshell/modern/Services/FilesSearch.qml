// Name search keeps the best matches and replaces the list as the walk
// finds better ones; content search reads text files in the same order.
// The process is killed when the query changes.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    property bool active: false
    property bool page: false
    property bool popup: false
    property string mode: "names"
    // home, computer, or folder. A folder scope uses rootPath when set,
    // otherwise the folder that is open.
    property string scope: "home"
    property string rootPath: ""
    // A manual pick stays until the open place implies a different search.
    property bool _pinned: false
    property string _anchor: ""
    property string _place: ""
    property string query: ""
    property var results: []
    readonly property bool running: proc.running

    signal dismiss()
    signal cleared()
    signal released()
    signal resumed()

    property var _batch: []
    property bool _fresh: false
    // The walk ran to its end: these results can stand in for a rerun.
    property bool _done: false

    function start(folder: string, text: string, hidden: bool, showPage: bool) {
        root.query = String(text || "");
        root.results = [];
        root._batch = [];
        root._fresh = false;
        root._done = false;
        paint.stop();
        if (!root.query.length) {
            root.stop();
            return;
        }
        // The folder stays put while suggestions stream in. The body
        // becomes the search page only after the text itself is submitted.
        root.page = showPage === true;
        root.active = root.page;
        proc.running = false;
        const where = root._where(folder);
        proc.command = [
            Paths.script("files-search.sh"),
            root.mode,
            "--root", where,
            "--near", folder || where,
            "--scope", root.scope === "home" || root.scope === "computer" ? root.scope : "folder",
            "--query", root.query,
            "--hidden", hidden ? "1" : "0"
        ];
        proc.running = true;
    }

    // Names, or what is written inside text files.
    function setMode(next: string) {
        root.mode = next === "contents" ? "contents" : "names";
        if (root.query.length) root.start(Files.path, root.query, Files.showHidden, root.page);
    }

    function choose(scope: string, path: string, folder: string, hidden: bool) {
        root._apply(scope, path, folder, hidden);
        const id = root._storageId(folder);
        root._pinned = id.length > 0;
        root._anchor = id;
    }

    function follow(folder: string) {
        const place = String(Files.place || "folder");
        const entered = root._place !== place;
        root._place = place;
        // Recent, trash, and network search the personal folder. Computer searches the computer.
        if (place === "recent" || place === "trash" || place === "network") {
            if (!entered)
                return;
            root._pinned = false;
            root._anchor = "";
            if (root.scope !== "home" || String(root.rootPath || "").length)
                root._apply("home", "", folder, Files.showHidden);
            return;
        }
        if (place !== "folder")
            return;
        const id = root._storageId(folder);
        if (!id.length)
            return;
        if (root._pinned) {
            if (root._anchor === id)
                return;
            root._pinned = false;
            root._anchor = "";
        }
        const auto = root._auto(folder);
        if (!auto || (root.scope === auto.scope && String(root.rootPath || "") === auto.path))
            return;
        root._apply(auto.scope, auto.path, folder, Files.showHidden);
    }

    function _apply(scope: string, path: string, folder: string, hidden: bool) {
        const next = scope === "computer" || scope === "folder" ? scope : "home";
        root.scope = next;
        root.rootPath = next === "folder" ? String(path || "") : "";
        if (!root.query.length)
            return;
        root.start(folder, root.query, hidden, root.page);
    }

    function _storageId(folder: string): string {
        const auto = root._auto(folder);
        return auto ? auto.scope + "\n" + auto.path : "";
    }

    function _auto(folder: string): var {
        const path = String(folder || "");
        if (path === "/")
            return { scope: "computer", path: "" };
        if (path.charAt(0) !== "/")
            return null;
        const home = String(Paths.home || "");
        if (home.charAt(0) === "/" && (path === home || path.indexOf(home + "/") === 0))
            return { scope: "home", path: "" };
        let best = "";
        const lists = [Storage.otherInternal, Storage.external];
        for (let n = 0; n < lists.length; n++) {
            const list = lists[n] || [];
            for (let i = 0; i < list.length; i++) {
                const mount = String(list[i].mount || "");
                if (mount.length < 2 || mount === home)
                    continue;
                if (path !== mount && path.indexOf(mount + "/") !== 0)
                    continue;
                if (mount.length > best.length)
                    best = mount;
            }
        }
        return best.length ? { scope: "folder", path: best } : null;
    }

    Connections {
        target: Files
        function onPathChanged() { root.follow(Files.path); }
        function onPlaceChanged() { root.follow(Files.path); }
    }

    Connections {
        target: Storage
        function onInternalChanged() { root.follow(Files.path); }
        function onExternalChanged() { root.follow(Files.path); }
    }

    function _where(folder: string): string {
        if (root.scope === "computer") return "/";
        if (root.scope === "folder") {
            const picked = String(root.rootPath || "");
            if (picked.charAt(0) === "/")
                return picked;
            if (String(folder || "").charAt(0) === "/")
                return folder;
        }
        return Paths.home;
    }

    // The search page as a back step: what was asked, and where.
    function saved(): var {
        if (!root.page || !root.query.length) return null;
        return { query: root.query, mode: root.mode, scope: root.scope, rootPath: root.rootPath, hidden: Files.showHidden,
                 results: root._done ? (root.results || []).slice() : null };
    }

    function resume(spot: var) {
        if (!spot || !String(spot.query || "").length)
            return;
        root.mode = String(spot.mode || root.mode);
        root.scope = String(spot.scope || "home");
        root.rootPath = String(spot.rootPath || "");
        root._pinned = true;
        root._anchor = root._storageId(Files.path);
        if (Array.isArray(spot.results) && spot.hidden === Files.showHidden) {
            // A finished search comes back as it was, without walking again.
            root.stop();
            root.query = String(spot.query); root.results = spot.results;
            root._done = true; root.page = true; root.active = true;
        } else
            root.start(Files.path, String(spot.query), Files.showHidden, true);
        root.resumed();
    }

    function openPage() {
        if (root.query.length) { root.page = true; root.active = true; }
    }

    function stop() {
        paint.stop();
        proc.running = false;
        root.page = false;
        root.active = false;
        root.query = "";
        root.results = [];
        root._batch = [];
        root._fresh = false;
    }

    function requestDismiss() { root.dismiss(); }
    function requestClear() { root.stop(); root.cleared(); }
    function requestRelease() { root.released(); }

    function _push(line: string) {
        const text = String(line || "").trim();
        if (!text.length || !root.query.length)
            return;
        let row = null;
        try { row = JSON.parse(text); } catch (e) { return; }
        if (!row || (row.q && row.q !== root.query))
            return;
        if (Array.isArray(row.replace)) {
            root._batch = row.replace;
            root._fresh = true;
            if (!paint.running)
                paint.start();
            return;
        }
        if (!row.path)
            return;
        const bag = root._batch.slice();
        bag.push(row);
        root._batch = bag;
        root._fresh = false;
        if (!paint.running)
            paint.start();
    }

    function _flush() {
        if (root._fresh) {
            const next = root._batch;
            root._batch = [];
            root._fresh = false;
            root.results = next;
            root.active = root.page && root.query.length > 0;
            return;
        }
        if (!root._batch.length)
            return;
        const rows = (root.results || []).concat(root._batch);
        root._batch = [];
        root.results = rows;
        root.active = root.page && root.query.length > 0;
    }

    Timer {
        id: paint
        interval: Motion.shortMs
        onTriggered: root._flush()
    }

    Process {
        id: proc
        running: false
        stdout: SplitParser { onRead: line => root._push(line) }
        stderr: StdioCollector {
            id: errBuf
            onStreamFinished: {
                const text = String(this.text || "").trim();
                // A /pattern/ that is no valid regular expression.
                if (text === "regex")
                    Notifications.toast(I18n.t("files.search.badRegex"), I18n.t("files.search.badRegexHint"), "");
                else if (text.length)
                    Logger.warn("Files", text.split("\n")[0]);
            }
        }
        onExited: (code) => { root._flush(); root._done = code === 0 && root.query.length > 0; }
    }
}
