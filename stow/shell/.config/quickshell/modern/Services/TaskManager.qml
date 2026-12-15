// The Taskmanager app's state (taskmanager.qml, its own process): which
// page is open, how the app list is sorted, and the app the user asked
// to end. Ending goes through Taskbar.close, the same path as the
// Applications panel, and only after the user confirms. launch() is how
// the shell (control panel) opens the app.
pragma Singleton

import Quickshell
import QtQuick
import "../Commons"
import "taskmgrModel.js" as Model

Singleton {
    id: root

    readonly property string appClass: "modern.taskmanager"
    property string page: "performance"
    property string category: "cpu"
    property string sortColumn: "cpu"
    property bool sortDescending: true
    // The row waiting for the confirm dialog, or null.
    property var pending: null

    // Empty in the shell, which only calls launch().
    readonly property var _all: {
        if (!TaskManagerStats.watching)
            return { apps: [], system: [] };
        void Taskbar.entries;
        const now = TaskManagerStats.now || {};
        return Model.rows(Taskbar.entries || [], TaskManagerStats.procs, root.appClass, root._nameOf,
                          { cpu: now.cpu, gpu: now.gpu, mem: now.ramUsed });
    }
    // What the Apps page shows: refreshed every two seconds, and its
    // order only every third refresh or when a column is picked, so rows
    // do not jump around while their figures change (Model.keepOrder).
    property var apps: []
    property var system: []
    // The machine's figures of the same sample as the list (its total line).
    property var totals: ({ cpu: 0, gpu: -1, mem: 0 })
    property var _order: []
    property int _ticks: 0

    function refreshList(resort: bool) {
        const sorted = Model.sorted(root._all.apps, root.sortColumn, root.sortDescending);
        const shown = Model.keepOrder(sorted, root._order, resort || root._ticks % 3 === 0);
        root._order = shown.map(r => r.id);
        root.apps = shown;
        root.system = root._all.system;
        root.totals = root._all.totals || root.totals;
        root._ticks++;
    }

    // The first samples arrive after the window opens: fill the list then.
    on_AllChanged: {
        if (root.apps.length === 0 && root._all.apps.length > 0)
            root.refreshList(true);
    }

    // The app's name for a row: ModernOS apps by their short name, others
    // by their launcher entry. A tray icon or a process row already is one.
    function _nameOf(e: var): string {
        if (!e || e.kind !== "window")
            return "";
        const own = ModernApps.shortName(String(e.title || ""));
        if (own.length)
            return own;
        const cls = String(e.cls || "").trim();
        const name = Apps.displayNameForHint(cls) || "";
        // No launcher entry: the class comes back as is. A bare word
        // (kitty) still reads as a name, a browser profile id does not.
        return name === cls && /[._]/.test(cls) ? "" : name;
    }

    // page: "" (as it was), "performance" or "apps".
    function launch(page: string) {
        const args = ["bash", Paths.script("modern-taskmanager")];
        if (page === "apps" || page === "performance")
            args.push("--page", page);
        Quickshell.execDetached(args);
    }

    function sortBy(column: string) {
        if (root.sortColumn === column) {
            root.sortDescending = !root.sortDescending;
        } else {
            root.sortColumn = column;
            root.sortDescending = column !== "name";
        }
        root.refreshList(true);
    }

    function ask(row: var) {
        if (row && row.closable === true && row.entry)
            root.pending = row;
    }

    function cancel() {
        root.pending = null;
    }

    // Ends the confirmed app. Only a row from the list can get here, and
    // the desktop and background-service rows are never closable.
    function confirm() {
        const row = root.pending;
        root.pending = null;
        if (!row || row.closable !== true || !row.entry)
            return;
        Taskbar.close(row.entry);
    }

    Timer {
        interval: 2000
        repeat: true
        running: TaskManagerStats.watching
        onTriggered: root.refreshList(false)
    }

    // The app list follows windows and background apps while it is shown.
    Timer {
        interval: 3000
        repeat: true
        triggeredOnStart: true
        running: TaskManagerStats.watching && root.page === "apps"
        onTriggered: {
            Hypr.refreshToplevels();
            RunningApps.refresh();
        }
    }
}
