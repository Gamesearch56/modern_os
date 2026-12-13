import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

// The two pages. Ctrl+1 and Ctrl+2 switch them from the keyboard.
ColumnLayout {
    spacing: Tokens.spacing.xs

    Repeater {
        model: [
            { id: "performance", key: "taskManager.nav.performance", icon: "utilities-system-monitor-symbolic" },
            { id: "apps", key: "taskManager.nav.apps", icon: "view-app-grid-symbolic" }
        ]
        delegate: MListItem {
            required property var modelData
            Layout.fillWidth: true
            variant: "nav"
            iconName: modelData.icon
            titleKey: modelData.key
            selected: TaskManager.page === modelData.id
            Accessible.selected: selected
            Accessible.description: I18n.t("taskManager.a11y.pageKey", { n: index + 1 })
            required property int index
            onClicked: TaskManager.page = modelData.id
            Keys.onDownPressed: TaskManager.page = "apps"
            Keys.onUpPressed: TaskManager.page = "performance"
        }
    }

    Item {
        Layout.fillHeight: true
    }
}
