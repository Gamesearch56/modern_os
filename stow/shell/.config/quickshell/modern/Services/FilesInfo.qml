pragma Singleton

import Quickshell
import QtQuick
import "../Commons"

// Facts for the file manager's Properties dialog and its "Open with" menu,
// through scripts/files-info.sh (read only). `mode` says what the dialog
// shows: "file" (a file or folder, with FilesAccess for its permissions)
// or "drive" (a mounted drive). A folder's contents are counted in the
// background; `apps` are the programs for one file's type, the default
// first. Answers for a path that is no longer asked about are dropped.
Singleton {
    id: root

    property string mode: "file"
    property string path: ""
    property var info: ({})
    property var count: ({})
    property bool counting: false
    property var drive: ({})
    property string driveName: ""
    property string appsFor: ""
    property var apps: []
    property bool appsLoading: false
    property bool openWithShown: false

    // Opens Properties for a file or folder ("file") or a drive's mount ("drive").
    function show(kind: string, target: string) {
        const p = String(target || "");
        root.mode = kind === "drive" ? "drive" : "file";
        root.path = p;
        root.info = ({});
        root.count = ({});
        root.drive = ({});
        root.counting = false;
        if (root.mode === "drive") {
            root.driveName = String(Files.menuName || "");
            facts.run(["drive", p], null, (out) => { if (root.path === p) root.drive = out; });
        } else {
            FilesAccess.load(p);
            facts.run(["info", p], null, (out) => {
                if (root.path !== p)
                    return;
                root.info = out;
                if (out.ok && out.dir)
                    root._count(p);
            });
        }
        Files.propertiesOpen = true;
    }

    function _count(p: string) {
        root.counting = true;
        counter.run(["count", p], null, (out) => {
            if (root.path !== p)
                return;
            root.count = out;
            root.counting = false;
        });
    }

    // The "Open with" menu for one file, where the context menu stood.
    function askApps(target: string) {
        const p = String(target || "");
        root.appsFor = p;
        root.apps = [];
        root.appsLoading = true;
        root.openWithShown = true;
        lister.run(["apps", p], null, (out) => {
            if (root.appsFor !== p)
                return;
            root.apps = out.ok ? (out.apps || []) : [];
            root.appsLoading = false;
        });
    }

    function openWith(desktopId: string, target: string) {
        root.openWithShown = false;
        const p = String(target || "");
        if (p.charAt(0) === "/" && String(desktopId || "").length)
            Quickshell.execDetached([Paths.script("files-open.sh"), "--with", String(desktopId), p]);
    }

    JsonJobs {
        id: facts
        script: "files-info.sh"
        tag: "FilesInfo"
    }

    JsonJobs {
        id: counter
        script: "files-info.sh"
        tag: "FilesInfo"
    }

    JsonJobs {
        id: lister
        script: "files-info.sh"
        tag: "FilesInfo"
    }
}
