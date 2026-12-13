import Quickshell
import QtQuick
import "../../Services"

// ModernOS Taskmanager: Leistung (graphs of every part) and Apps (what
// each running app uses, with End). Samples only while the window lives.
Scope {
    Component.onCompleted: {
        TaskManagerStats.watching = true;
        Diagnostics.watching = true;
    }

    LazyLoader {
        active: true
        TaskManagerWindow {}
    }
}
