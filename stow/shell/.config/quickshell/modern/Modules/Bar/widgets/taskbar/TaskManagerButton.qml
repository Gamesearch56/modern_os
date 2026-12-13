import QtQuick
import "../../../../Commons"
import "../../../../Widgets"
import "../../../../Services"

// The same Taskmanager button as in the control panel, here opening its
// Apps page: what each app in this list uses. The panel closes first.
MIconButton {
    signal opening()

    iconName: "utilities-system-monitor-symbolic"
    key: "taskManager.open"
    tip: true
    tabFocus: false
    onClicked: {
        opening();
        Popups.dismiss();
        Taskbar.hide();
        TaskManager.launch("apps");
    }
}
