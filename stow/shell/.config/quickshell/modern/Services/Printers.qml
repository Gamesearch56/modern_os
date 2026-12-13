pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

// Printers for Settings → Printers and the print dialog of Files, the
// image viewer and the text editor (Modules/Print). Everything goes
// through scripts/printers.sh, which checks names and addresses and
// asks for the password only to add or remove a printer and to set up
// the print service. Failures land in printers.log, which Report a
// problem attaches (printing.txt).
Singleton {
    id: root

    property bool loaded: false
    property bool cups: true
    property bool running: true
    property var printers: []
    property string defaultName: ""
    property var jobs: []
    property var found: []
    property bool loading: false
    property bool searching: false
    property bool searched: false
    // One change at a time: add, remove, default, test, cancel, print, setup.
    property string busyOp: ""
    property string busyName: ""
    property string errorKey: ""
    property string errorDetail: ""
    property string errorOp: ""
    property int watchers: 0

    // The print dialog: one per window process, opened by ask().
    property bool dialogOpen: false
    property string dialogPath: ""
    property string dialogTitle: ""
    property string _dialogText: ""

    readonly property bool busy: root.busyOp.length > 0
    readonly property bool ready: root.cups && root.running
    readonly property bool hasPrinters: (root.printers || []).length > 0

    signal finished(string op, bool ok)

    // Files the print path handles without a viewer: PDF, pictures,
    // text (cups-filters converts each).
    readonly property string _kinds: "|pdf|ps|png|jpg|jpeg|jfif|gif|bmp|tif|tiff|webp|pnm|ppm|pgm|pbm|txt|text|md|log|csv|json|conf|ini|xml|yaml|yml|toml|sh|py|js|qml|c|h|cpp|rs|go|"

    function printable(path: string): bool {
        const p = String(path || "");
        const base = p.slice(p.lastIndexOf("/") + 1);
        const dot = base.lastIndexOf(".");
        return p.charAt(0) === "/" && dot > 0 && root._kinds.indexOf("|" + base.slice(dot + 1).toLowerCase() + "|") >= 0;
    }

    function printerLabel(p: var): string {
        if (!p)
            return "";
        return String(p.info || "").length ? String(p.info) : String(p.name || "");
    }

    function refresh() {
        if (statusProc.running)
            return;
        root.loading = true;
        statusProc.running = true;
    }

    function discover() {
        if (findProc.running || !root.ready)
            return;
        root.searching = true;
        findProc.running = true;
    }

    function watch(on: bool) {
        root.watchers = Math.max(0, root.watchers + (on ? 1 : -1));
        if (on)
            root.refresh();
    }

    function _run(op: string, name: string, args: var, stdinText: string) {
        if (root.busy)
            return false;
        root.busyOp = op;
        root.busyName = name || "";
        root.errorKey = "";
        root.errorDetail = "";
        root.errorOp = "";
        root._dialogText = stdinText || "";
        actProc.stdinEnabled = root._dialogText.length > 0;
        actProc.command = [Paths.script("printers.sh")].concat(args);
        actProc.running = true;
        return true;
    }

    function clearError() {
        root.errorKey = "";
        root.errorDetail = "";
        root.errorOp = "";
    }

    function add(name: string, uri: string, info: string) {
        root._run("add", name, ["add", name, uri, info || name], "");
    }
    function addAddress(address: string) {
        const a = String(address || "").trim();
        const host = a.replace(/^[a-z]+:\/\//, "").split(/[\/:]/)[0];
        root._run("add", host, ["add", "Printer_" + host.replace(/[^A-Za-z0-9]+/g, "_").slice(0, 40), a, host], "");
    }
    function remove(name: string) {
        root._run("remove", name, ["remove", name], "");
    }
    function setDefault(name: string) {
        root._run("default", name, ["default", name], "");
    }
    function testPage(name: string) {
        root._run("test", name, ["test", name], "");
    }
    function cancel(job: string) {
        root._run("cancel", job, ["cancel", job], "");
    }
    function setup() {
        root._run("setup", "", ["setup"], "");
    }

    // o: { printer, copies, sides: one|long|short, color: color|mono, pages }
    function submit(o: var) {
        const args = ["print", root._dialogPathOrStdin(), String(o.printer || ""), String(o.copies || 1),
            String(o.sides || "one"), String(o.color || "color"), String(o.pages || ""), root.dialogTitle];
        root._run("print", String(o.printer || ""), args, root._pendingText);
    }

    property string _pendingText: ""
    function _dialogPathOrStdin(): string {
        return root._pendingText.length ? "-" : root.dialogPath;
    }

    // Files and the image viewer print a file; the text editor passes
    // its text, so unsaved changes print as shown.
    function ask(path: string, title: string) {
        let p = String(path || "");
        if (p.indexOf("file://") === 0)
            p = decodeURIComponent(p.slice(7));
        root._pendingText = "";
        root.dialogPath = p;
        root.dialogTitle = String(title || p.slice(p.lastIndexOf("/") + 1));
        root._openDialog();
    }
    function askText(text: string, title: string) {
        root._pendingText = String(text || "");
        root.dialogPath = "";
        root.dialogTitle = String(title || "Text");
        root._openDialog();
    }
    function _openDialog() {
        root.errorKey = "";
        root.errorOp = "";
        root.dialogOpen = true;
        root.refresh();
    }
    function closeDialog() {
        root.dialogOpen = false;
        root._pendingText = "";
    }

    // Report a problem with printing.txt ticked, from any window.
    function report() {
        Quickshell.execDetached([Paths.script("modern"), "report", "printing"]);
    }

    // Settings lives in the main shell; the editor and the image viewer
    // are their own processes, so this goes through its IPC.
    function openSettings() {
        Quickshell.execDetached(["qs", "-c", "modern", "ipc", "call", "settings", "openAt", "printers"]);
    }

    function _notify(key: string, params: var) {
        Quickshell.execDetached(["notify-send", "--app-name=ModernOS", "--icon=printer",
            I18n.t("printers.title"), I18n.t(key, params || {})]);
    }

    Timer {
        interval: 4000
        repeat: true
        running: root.watchers > 0 || (root.dialogOpen && root.busyOp === "print")
        onTriggered: root.refresh()
    }

    Process {
        id: statusProc
        running: false
        command: [Paths.script("printers.sh"), "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(String(this.text || "{}"));
                    root.cups = d.cups === true;
                    root.running = d.running === true;
                    root.printers = d.printers || [];
                    root.defaultName = String(d["default"] || "");
                    root.jobs = d.jobs || [];
                } catch (e) {
                    Logger.warn("Printers", "status: " + e);
                }
                root.loaded = true;
                root.loading = false;
            }
        }
        onExited: (code) => {
            if (code !== 0)
                root.loading = false;
        }
    }

    Process {
        id: findProc
        running: false
        command: [Paths.script("printers.sh"), "discover"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.found = JSON.parse(String(this.text || "{}")).found || [];
                } catch (e) {
                    root.found = [];
                }
                root.searching = false;
                root.searched = true;
            }
        }
        onExited: (code) => {
            if (code !== 0)
                root.searching = false;
        }
    }

    Process {
        id: actProc
        running: false
        onStarted: {
            if (root._dialogText.length) {
                actProc.write(root._dialogText);
                actProc.stdinEnabled = false;
            }
            root._dialogText = "";
        }
        stdout: StdioCollector {
            id: actOut
        }
        onExited: (code) => {
            const op = root.busyOp;
            const name = root.busyName;
            let d = {};
            try {
                d = JSON.parse(String(actOut.text || "{}"));
            } catch (e) {
                d = { ok: false, error: "crash" };
            }
            const ok = code === 0 && d.ok === true;
            root.busyOp = "";
            root.busyName = "";
            if (!ok) {
                root.errorOp = op;
                root.errorKey = "printers.errors." + String(d.error || "failed");
                root.errorDetail = String(d.detail || "");
                // pkexec: 126 dialog dismissed, 127 not authorised.
                if (code === 126 || /dismissed|Not authorized/i.test(root.errorDetail))
                    root.errorKey = "printers.errors.denied";
                Logger.warn("Printers", op + " failed: " + (d.error || code) + " " + root.errorDetail);
            } else if (op === "print") {
                root._notify("printers.sent", { name: root.dialogTitle });
                root.closeDialog();
            } else if (op === "test") {
                root._notify("printers.testSent", { name: name });
            } else if (op === "add") {
                root.found = (root.found || []).filter(f => f.name !== name);
            }
            root.refresh();
            root.finished(op, ok);
        }
    }
}
