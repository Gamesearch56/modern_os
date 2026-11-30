pragma Singleton
// Zip the current selection into this folder, or extract an archive
// beside itself (zip, tar, gzip, bz2, xz, 7z). Never hand off to Nautilus.
import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    property var _sources: []
    property string _out: ""
    // The bar waits before it appears, so a small archive does not flash it.
    readonly property bool busy: proc.running

    function ask() {
        const rows = Files.selected || [];
        const list = [];
        for (let i = 0; i < rows.length; i++) {
            const path = String(rows[i] || "");
            if (path.charAt(0) === "/")
                list.push(path);
        }
        if (!list.length || Files.place !== "folder" || Files.path.charAt(0) !== "/")
            return;
        root._sources = list;
        Files.namingKind = "zip";
        Files.naming = true;
    }

    function pack(name: string) {
        let leaf = String(name || "").trim();
        if (!leaf.toLowerCase().endsWith(".zip"))
            leaf += ".zip";
        const parent = String(Files.path || "");
        const dest = parent === "/" ? "/" + leaf : parent + "/" + leaf;
        Files.naming = false;
        root._run(["pack", dest].concat(root._sources));
    }

    function _stem(base: string): string {
        const name = base.toLowerCase();
        const suffixes = [".tar.gz", ".tar.bz2", ".tar.xz", ".tgz", ".tbz2", ".txz", ".tar", ".zip", ".7z", ".bz2", ".xz", ".gz"];
        for (let i = 0; i < suffixes.length; i++) {
            const suffix = suffixes[i];
            if (name.endsWith(suffix) && base.length > suffix.length)
                return base.slice(0, base.length - suffix.length);
        }
        return base;
    }

    function isZip(entry: var): bool {
        if (!entry || entry.dir)
            return false;
        const name = String(entry.name || entry.path || "").toLowerCase();
        const suffixes = [".tar.gz", ".tar.bz2", ".tar.xz", ".tgz", ".tbz2", ".txz", ".tar", ".zip", ".7z", ".bz2", ".xz", ".gz"];
        for (let i = 0; i < suffixes.length; i++)
            if (name.endsWith(suffixes[i]))
                return true;
        return false;
    }

    function openZip(entry: var): bool {
        if (!entry || entry.dir || Files.place === "trash" || Files.place === "network")
            return false;
        if (!root.isZip(entry))
            return false;
        const path = String(entry.path || "");
        if (path.charAt(0) !== "/")
            return false;
        root.unpack(path);
        return true;
    }

    function unpack(path: string) {
        const file = String(path || "");
        const slash = file.lastIndexOf("/");
        const base = slash >= 0 ? file.slice(slash + 1) : file;
        const stem = root._stem(base);
        const parent = slash > 0 ? file.slice(0, slash) : "/";
        const leaf = stem.length ? stem : "archive";
        const dest = parent === "/" ? "/" + leaf : parent + "/" + leaf;
        root._run(["unpack", file, dest]);
    }

    function _run(args: var) {
        if (proc.running)
            return;
        root._out = "";
        proc.command = [Paths.script("files-zip.sh")].concat(args);
        proc.running = true;
    }

    Process {
        id: proc
        running: false
        stdout: StdioCollector { id: outBuf }
        stderr: StdioCollector { id: errBuf }
        onExited: (code) => {
            if (code !== 0) {
                Files.failed(String(errBuf.text || "").trim() || "refused");
                return;
            }
            let info = ({});
            try { info = JSON.parse(String(outBuf.text || "{}")); } catch (e) { info = ({}); }
            const made = String(info.path || "");
            if (made.charAt(0) === "/") {
                FilesUndo.note(["touch", made], JSON.stringify({ path: made }));
                Files.selected = [made];
            }
            Files.refresh();
        }
    }
}
