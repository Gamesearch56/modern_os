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

    // Shared by the header and every row so the columns line up.
    readonly property var cols: ({
        cpu: Tokens.spacing.xxl * 2.25,
        gpu: Tokens.spacing.xxl * 2.25,
        mem: Tokens.spacing.xxl * 3.75,
        io: Tokens.spacing.xxl * 3.5,
        end: Tokens.spacing.xxl * 1.25
    })
    readonly property var all: TaskManager.apps.concat(TaskManager.system)

    ListModel { id: rows }
    // Each row's processes (taskmgrModel.members) and which rows are open:
    // kept here, by row id, so an open row stays open across samples.
    property var members: ({})
    property var open: ({})

    function toggle(id: string) {
        const next = Object.assign({}, root.open);
        next[id] = !next[id];
        root.open = next;
    }

    signal navRequested()

    // Keyboard entry from the side list: the first row.
    function focusFirst() {
        if (view.count === 0)
            return;
        view.positionViewAtBeginning();
        const first = view.itemAtIndex(0);
        if (first)
            first.forceActiveFocus();
    }

    function rowById(id: string): var {
        for (let i = 0; i < root.all.length; i++) {
            if (root.all[i].id === id)
                return root.all[i];
        }
        return null;
    }

    function sync() {
        const want = root.all;
        const lists = {};
        for (const r of want)
            lists[r.id] = r.members || [];
        root.members = lists;
        for (let i = 0; i < want.length; i++) {
            const r = want[i];
            const system = r.id.indexOf("system:") === 0;
            const notes = [];
            if (r.background)
                notes.push(I18n.t("taskManager.apps.background"));
            if (r.shared)
                notes.push(I18n.t("taskManager.apps.shared"));
            else if (r.sharedWith)
                notes.push(I18n.t("taskManager.apps.sharedWith", { name: r.sharedWith }));
            if (r.detail)
                notes.push(r.detail);
            const data = {
                rowId: r.id, title: r.titleKey ? I18n.t(r.titleKey) : r.title, subtitle: notes.join(" \u00b7 "),
                icon: r.icon || "", iconUrl: r.iconUrl || "", dashes: !!r.shared || !!r.sharedWith,
                closable: !!r.closable, group: system ? "system" : "apps",
                cpu: Number(r.cpu) || 0, gpu: Number(r.gpu) || 0, mem: Number(r.mem) || 0, io: Number(r.io) || 0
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
        Layout.leftMargin: Tokens.spacing.md
        Layout.rightMargin: Tokens.spacing.xs
        cols: root.cols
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
            // No app running: the Apps heading stays, with one quiet line
            // under it, above the System rows.
            header: Column {
                width: view.width
                visible: TaskManagerStats.ready && TaskManager.apps.length === 0
                height: visible ? implicitHeight : 0
                spacing: Tokens.spacing.xs
                bottomPadding: visible ? Tokens.spacing.xs : 0
                MText {
                    leftPadding: Tokens.spacing.md
                    key: "taskManager.nav.apps"
                    styleName: "labelLarge"
                    color: Colors.color.primary
                }
                Rectangle {
                    width: parent.width
                    implicitHeight: Tokens.spacing.xxl * 1.75
                    radius: Tokens.radius.small
                    color: Colors.color.surfaceContainer
                    MText {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: Tokens.spacing.md
                        key: "taskManager.apps.empty"
                        styleName: "bodyMedium"
                        color: Colors.color.onSurfaceVariant
                    }
                }
            }
            section.property: "group"
            section.delegate: MText {
                required property string section
                width: view.width
                height: implicitHeight + (section === "system" ? Tokens.spacing.lg : Tokens.spacing.xs)
                verticalAlignment: Text.AlignTop
                topPadding: section === "system" ? Tokens.spacing.lg : 0
                leftPadding: Tokens.spacing.md
                key: section === "system" ? "taskManager.apps.system" : "taskManager.nav.apps"
                styleName: "labelLarge"
                color: Colors.color.primary
            }
            delegate: AppRow {
                required property int index
                width: view.width
                cols: root.cols
                Keys.onLeftPressed: root.navRequested()
                onMoveRequested: (delta) => {
                    const n = Math.max(0, Math.min(view.count - 1, index + delta));
                    view.positionViewAtIndex(n, ListView.Contain);
                    const next = view.itemAtIndex(n);
                    if (next)
                        next.forceActiveFocus();
                }
                gpuKnown: TaskManagerStats.now.gpuProcs === true
                processes: root.members[rowId] || []
                expanded: !!root.open[rowId]
                onToggleRequested: root.toggle(rowId)
                onEndRequested: (id) => TaskManager.ask(root.rowById(id))
            }
        }

    }

    MText {
        Layout.fillWidth: true
        visible: TaskManagerStats.ready
        // The sample the list shows, so the rows add up to it. GPU is the
        // whole card's use; left out when the driver says none.
        key: (TaskManager.totals.gpu ?? -1) >= 0 ? "taskManager.apps.summaryGpu" : "taskManager.apps.summary"
        params: ({
            count: TaskManager.apps.length,
            cpu: Model.percent(TaskManager.totals.cpu),
            gpu: Model.percent(TaskManager.totals.gpu),
            mem: Model.bytes(TaskManager.totals.mem)
        })
        styleName: "bodySmall"
        color: Colors.color.onSurfaceVariant
    }
}
