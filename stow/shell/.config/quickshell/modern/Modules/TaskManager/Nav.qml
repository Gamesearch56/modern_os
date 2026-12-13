import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

// The two pages. Up/Down switch them, Right goes into the page,
// Ctrl+1 and Ctrl+2 switch from anywhere.
ColumnLayout {
    id: root

    spacing: Tokens.spacing.xs
    signal contentRequested()

    function focusCurrent() {
        const item = pages.itemAt(TaskManager.page === "apps" ? 1 : 0);
        if (item)
            item.forceActiveFocus();
    }

    function _go(page: string) {
        TaskManager.page = page;
        Qt.callLater(root.focusCurrent);
    }

    Repeater {
        id: pages
        model: [
            { id: "performance", key: "taskManager.nav.performance", icon: "utilities-system-monitor-symbolic" },
            { id: "apps", key: "taskManager.nav.apps", icon: "view-app-grid-symbolic" }
        ]
        delegate: MListItem {
            required property var modelData
            required property int index
            Layout.fillWidth: true
            variant: "nav"
            iconName: modelData.icon
            titleKey: modelData.key
            selected: TaskManager.page === modelData.id
            Accessible.selected: selected
            Accessible.description: I18n.t("taskManager.a11y.pageKey", { n: index + 1 })
            onClicked: TaskManager.page = modelData.id
            Keys.onDownPressed: root._go("apps")
            Keys.onUpPressed: root._go("performance")
            Keys.onRightPressed: root.contentRequested()
        }
    }

    Item {
        Layout.fillHeight: true
    }
}
