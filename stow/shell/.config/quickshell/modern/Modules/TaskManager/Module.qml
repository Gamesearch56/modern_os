import Quickshell
import Quickshell.Io
import QtQuick
import "../../Services"

// ModernOS Taskmanager: Leistung (graphs of every part) and Apps (what
// each running app uses, with End). Samples only while the window lives.
Scope {
    Component.onCompleted: {
        TaskManagerStats.watching = true;
        Diagnostics.watching = true;
        // scripts/modern-taskmanager --page (the Applications panel: apps).
        const page = Quickshell.env("MODERN_TASKMANAGER_PAGE") || "";
        if (page === "apps" || page === "performance")
            TaskManager.page = page;
    }

    // An open window switches page when asked again (modern-taskmanager
    // --page calls this over `qs -p … ipc`).
    IpcHandler {
        target: "taskmanager"
        function show(page: string) {
            if (page === "apps" || page === "performance")
                TaskManager.page = page;
        }
    }

    LazyLoader {
        active: true
        TaskManagerWindow {}
    }
}
