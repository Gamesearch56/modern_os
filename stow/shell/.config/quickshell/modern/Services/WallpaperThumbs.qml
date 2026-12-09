// Disk JPEG thumbs for wallpaper tiles. Owns the cache process; the
// Wallpaper singleton exposes tileSource() so Modules never spawn it.
import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Item {
    id: root

    property var map: ({})
    property int rev: 0
    property var _paths: []
    property var _buf: ({})

    function drop(path: string): bool {
        const p = String(path || "");
        if (!p.length || typeof root.map[p] !== "string")
            return false;
        const next = Object.assign({}, root.map);
        delete next[p];
        root.map = next;
        root.rev++;
        return true;
    }

    function has(path: string): bool {
        void root.rev;
        const t = root.map[String(path || "")];
        return typeof t === "string" && t.length > 0;
    }

    function url(path: string): string {
        void root.rev;
        const p = String(path || "");
        if (!p.length)
            return "";
        const t = root.map[p];
        if (typeof t === "string" && t.length > 0)
            return "file://" + t;
        return "file://" + p;
    }

    function rebuild(paths) {
        const list = Array.isArray(paths)
            ? paths.map(p => String(p || "")).filter(p => p.length > 0)
            : [];
        root._paths = list;
        proc.running = false;
        root._buf = ({});
        // Keep the thumbs of pictures still listed: a thumb's name carries
        // the picture's mtime and size, so an edited picture gets a new
        // one from the script. Clearing them made every tile fall back to
        // its original and swap again, which flickered on each open. A
        // thumb remade after Storage cleanup comes back marked `new`
        // (_ingest), so its tile loads it again.
        const keep = {};
        let dropped = false;
        for (const p of Object.keys(root.map)) {
            if (list.indexOf(p) >= 0)
                keep[p] = root.map[p];
            else
                dropped = true;
        }
        if (dropped) {
            root.map = keep;
            root.rev++;
        }
        if (list.length === 0)
            return;
        Qt.callLater(() => {
            proc.command = [Paths.script("wallpaper-thumbs.sh")].concat(root._paths);
            proc.running = true;
        });
    }

    function _ingest(line: string) {
        const t = String(line || "");
        const i = t.indexOf("\t");
        if (i <= 0)
            return;
        const src = t.slice(0, i);
        const rest = t.slice(i + 1).split("\t");
        const dest = rest[0] || "";
        if (!src.length || !dest.length)
            return;
        const buf = Object.assign({}, root._buf);
        // Made just now, maybe under a name a tile still holds from before
        // the cache was cleared: a new URL makes the tile load it again.
        buf[src] = rest[1] === "new" ? dest + "?v=" + Date.now() : dest;
        root._buf = buf;
        flush.restart();
    }

    function _flush() {
        const buf = root._buf;
        if (!buf || Object.keys(buf).length === 0)
            return;
        root._buf = ({});
        // Only a new or changed thumb re-points tiles.
        if (Object.keys(buf).every(k => root.map[k] === buf[k]))
            return;
        root.map = Object.assign({}, root.map, buf);
        root.rev++;
    }

    Timer {
        id: flush
        interval: Motion.shortMs
        repeat: false
        onTriggered: root._flush()
    }

    Process {
        id: proc
        stdout: SplitParser {
            onRead: (line) => root._ingest(line)
        }
        onExited: root._flush()
    }
}
