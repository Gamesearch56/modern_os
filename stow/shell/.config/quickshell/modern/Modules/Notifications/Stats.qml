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
        // The full picture: graphs and what each app uses.
        MIconButton {
            iconName: "utilities-system-monitor-symbolic"
            key: "taskManager.open"
            tip: true
            tipEdge: "left"
            size: Tokens.spacing.xl
            iconSize: Tokens.icon.sm
            onClicked: {
                Notifications.hide();
                TaskManager.launch();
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
