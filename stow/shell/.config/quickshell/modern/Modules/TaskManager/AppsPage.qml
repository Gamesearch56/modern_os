import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"
import "../../Services/taskmgrModel.js" as Model

// Apps: every running app with what it uses now, sortable by column, and
// End behind a confirm step. Below, the desktop and background services,
// which can be watched but not ended here. Rows are updated in place so
// scrolling, hover and a half-done click survive the next sample.
ColumnLayout {
    id: root

    spacing: Tokens.spacing.sm

    readonly property real numWidth: Tokens.spacing.xxl * 3.25
    readonly property real endWidth: Tokens.spacing.xxl * 1.25
    readonly property var all: TaskManager.apps.concat(TaskManager.system)

    ListModel { id: rows }

    function rowById(id: string): var {
        for (let i = 0; i < root.all.length; i++) {
            if (root.all[i].id === id)
                return root.all[i];
        }
        return null;
    }

    function sync() {
        const want = root.all;
        for (let i = 0; i < want.length; i++) {
            const r = want[i];
            const data = {
                rowId: r.id, title: r.titleKey ? I18n.t(r.titleKey) : r.title, icon: r.icon || "",
                iconUrl: r.iconUrl || "", background: !!r.background, shared: !!r.shared,
                closable: !!r.closable, system: r.id.indexOf("system:") === 0,
                cpu: Number(r.cpu) || 0, mem: Number(r.mem) || 0, io: Number(r.io) || 0
            };
            let at = -1;
            for (let j = i; j < rows.count; j++) {
                if (rows.get(j).rowId === r.id) {
                    at = j;
                    break;
                }
            }
            if (at < 0)
                rows.insert(i, data);
            else {
                if (at !== i)
                    rows.move(at, i, 1);
                rows.set(i, data);
            }
        }
        if (rows.count > want.length)
            rows.remove(want.length, rows.count - want.length);
    }

    onAllChanged: root.sync()
    Component.onCompleted: root.sync()

    AppsHeader {
        Layout.fillWidth: true
        numWidth: root.numWidth
        endWidth: root.endWidth
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        ListView {
            id: view
            anchors.fill: parent
            clip: true
            spacing: Tokens.spacing.xs
            boundsBehavior: Flickable.StopAtBounds
            model: rows
            section.property: "system"
            section.delegate: MText {
                required property string section
                visible: section === "true"
                height: visible ? implicitHeight + Tokens.spacing.md : 0
                width: view.width
                verticalAlignment: Text.AlignBottom
                key: "taskManager.apps.system"
                styleName: "titleSmall"
                color: Colors.color.onSurfaceVariant
            }
            delegate: AppRow {
                width: view.width
                numWidth: root.numWidth
                endWidth: root.endWidth
                onEndRequested: (id) => TaskManager.ask(root.rowById(id))
            }
        }

        MEmptyState {
            anchors.centerIn: parent
            visible: TaskManagerStats.ready && TaskManager.apps.length === 0
            iconName: "view-app-grid-symbolic"
            titleKey: "taskManager.apps.empty"
        }
    }

    MText {
        Layout.fillWidth: true
        visible: TaskManagerStats.ready
        key: "taskManager.apps.summary"
        params: ({
            count: TaskManager.apps.length,
            cpu: Model.percent(TaskManagerStats.now.cpu),
            mem: Model.bytes(TaskManagerStats.now.ramUsed)
        })
        styleName: "bodySmall"
        color: Colors.color.onSurfaceVariant
    }
}
