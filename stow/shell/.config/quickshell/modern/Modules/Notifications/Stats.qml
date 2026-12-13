import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

ColumnLayout {
    Layout.fillWidth: true
    spacing: Tokens.spacing.sm

    RowLayout {
        Layout.fillWidth: true
        MText {
            key: "bar.performance"
            styleName: "titleSmall"
            Layout.fillWidth: true
        }
        // The full picture (graphs, what each app uses). Small and in the
        // muted ink of a secondary action, so it does not compete with
        // the toggles above.
        MIconButton {
            iconName: "utilities-system-monitor-symbolic"
            key: "taskManager.open"
            tip: true
            tipEdge: "left"
            size: Tokens.icon.sm
            iconSize: Tokens.icon.xs
            glyphColor: Colors.color.onSurfaceVariant
            onClicked: {
                Notifications.hide();
                TaskManager.launch("performance");
            }
        }
    }

    MPerfGrid {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.xs
        cpuPercent: SystemStats.cpuPercent
        gpuPercent: SystemStats.gpuPercent
        ramPercent: SystemStats.ramPercent
        diskPercent: SystemStats.diskPercent
        cpuTemp: SystemStats.cpuTemp
        tempPercent: SystemStats.tempPercent
    }
}
