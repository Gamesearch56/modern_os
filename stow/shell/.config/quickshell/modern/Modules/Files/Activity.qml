// When the location field should show its bead. A long copy uses the
// card instead, until that card is closed.
import QtQuick
import "../../Commons"
import "../../Services"

Item {
    id: root

    property bool slow: false

    Timer {
        id: lag
        interval: Motion.longMs
        onTriggered: root.slow = root._pending()
    }

    function _mutating(): bool {
        return Files.working || FilesTrash.working || FilesUndo.playing;
    }

    function _pending(): bool {
        return root._mutating() || Files.busy || FilesSearch.running || FilesSizes.running || FilesZip.busy;
    }

    function _watch() {
        if (!root._pending()) {
            lag.stop();
            root.slow = false;
            return;
        }
        // The card is the indicator while it is open. Closing it brings
        // the bead back for whatever is still running.
        if (root._mutating()) {
            lag.stop();
            root.slow = !FilesProgress.card;
            return;
        }
        if (!root.slow && !lag.running)
            lag.start();
    }

    function _leave() {
        FilesSizes.stop();
        FilesSearch.stop();
        root.slow = false;
        lag.stop();
        root._watch();
    }

    function _measure() {
        if (Files.open && Files.showSize && Files.place === "favorites") {
            FilesSizes.startPaths("place:favorites", FilesPlaces.favoriteRows(Config.files.favorites).filter(e => e.dir).map(e => e.path));
            return;
        }
        if (!Files.open || Files.place !== "folder" || !Files.showSize || !Files.path.length) {
            FilesSizes.stop();
            return;
        }
        FilesSizes.start(Files.path, Files.showHidden);
    }

    function _applySizes(folder: string, sizes: var) {
        if (folder === "place:favorites") {
            FilesSizes.favorites = Object.assign({}, FilesSizes.favorites, sizes || {});
            return;
        }
        if (Files.place !== "folder" || Files.path !== folder || !sizes)
            return;
        const rows = (Files.entries || []).slice();
        let changed = false;
        for (let i = 0; i < rows.length; i++) {
            const size = sizes[rows[i].path];
            if (size === undefined || Number(rows[i].size) === Number(size))
                continue;
            rows[i] = Object.assign({}, rows[i], { size: size });
            changed = true;
        }
        if (!changed)
            return;
        Files.entries = Files.sortKey === "size" ? root._orderSize(rows) : rows;
    }

    function _orderSize(rows: var): var {
        const desc = Files.sortDesc !== false;
        function cmp(a, b) {
            const d = Number(a.size) - Number(b.size);
            if (d !== 0)
                return desc ? (d > 0 ? -1 : 1) : (d > 0 ? 1 : -1);
            const an = String(a.name || "").toLowerCase();
            const bn = String(b.name || "").toLowerCase();
            return an < bn ? -1 : (an > bn ? 1 : 0);
        }
        if (!Files.foldersFirst)
            return rows.slice().sort(cmp);
        const dirs = [];
        const files = [];
        for (let i = 0; i < rows.length; i++) {
            if (rows[i].dir)
                dirs.push(rows[i]);
            else
                files.push(rows[i]);
        }
        dirs.sort(cmp);
        files.sort(cmp);
        return dirs.concat(files);
    }

    Connections {
        target: Files
        function onPathChanged() {
            if (Files.place === "folder")
                FilesTabs.follow(Files.path);
            root._leave();
        }
        function onPlaceChanged() {
            FilesTabs.follow(Files.place === "folder" ? Files.path : "place:" + Files.place);
            root._leave();
        }
        function onListed() { root._measure(); }
        function onShowSizeChanged() { root._measure(); }
        function onBusyChanged() { root._watch(); }
        function onWorkingChanged() { root._watch(); }
        function onOpenedFile(path) { FilesPlaces.record(path); }
        function onFailed(reason) {
            const why = String(reason || "");
            const key = why === "denied" ? "files.noAccess" : why === "protected" ? "files.protected" : why === "connect" ? "files.network.refused" : why === "taken" ? "files.zip.taken" : why === "trashLeft" ? "files.emptyLeft" : "files.refused";
            Notifications.toast(I18n.t(key), "");
        }
        function onOpenChanged() {
            if (!Files.open)
                FilesSizes.stop();
            else {
                Storage.watching = true;
                FilesPlaces.reload();
            }
            root._watch();
        }
    }

    Connections {
        target: FilesSearch
        function onRunningChanged() { root._watch(); }
    }

    Connections {
        target: FilesZip
        function onBusyChanged() { root._watch(); }
    }

    Connections {
        target: FilesUndo
        function onPlayingChanged() { root._watch(); }
    }

    Connections {
        target: FilesSizes
        function onRunningChanged() { root._watch(); }
        function onBatch(folder, sizes) { root._applySizes(folder, sizes); }
    }

    Connections {
        target: FilesPlaces
        function onMounted(path) { Files.go(path, true); }
        function onFavoritesKnown() { if (Files.place === "favorites") root._measure(); }
    }

    Connections {
        target: FilesTrash
        function onChanged() { Files.refresh(); }
        function onBusyChanged() { root._watch(); }
        function onWorkingChanged() { root._watch(); }
        function onFailed(reason) { Files.failed(reason); }
    }

    Connections {
        target: FilesProgress
        function onCardChanged() { root._watch(); }
    }
}
