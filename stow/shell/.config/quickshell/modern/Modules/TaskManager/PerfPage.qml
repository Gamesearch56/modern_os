import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"
import "../../Services/taskmgrModel.js" as Model

// Leistung: a card per part on the left (its figure and a small graph),
// the chosen part large on the right with all its figures.
RowLayout {
    id: root

    spacing: Tokens.spacing.lg

    readonly property var cats: Model.categories(TaskManagerStats.now, {
        cpu: TaskManagerStats.cpu, ram: TaskManagerStats.ram, gpu: TaskManagerStats.gpu,
        diskRead: TaskManagerStats.diskRead, diskWrite: TaskManagerStats.diskWrite,
        netDown: TaskManagerStats.netDown, netUp: TaskManagerStats.netUp
    }, { cpu: Diagnostics.cpu, gpu: Diagnostics.gpu, details: Diagnostics.details })
    readonly property var current: {
        for (let i = 0; i < root.cats.length; i++) {
            if (root.cats[i].id === TaskManager.category)
                return root.cats[i];
        }
        return root.cats[0];
    }

    Flickable {
        Layout.preferredWidth: Tokens.spacing.xxl * 7
        Layout.fillHeight: true
        contentHeight: list.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: list
            width: parent.width
            spacing: Tokens.spacing.sm

            Repeater {
                id: cards
                model: root.cats
                PerfCard {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    cat: modelData
                    selected: root.current && root.current.id === modelData.id
                    onClicked: TaskManager.category = modelData.id
                    onMoveRequested: (delta) => {
                        const n = Math.max(0, Math.min(root.cats.length - 1, index + delta));
                        TaskManager.category = root.cats[n].id;
                        const next = cards.itemAt(n);
                        if (next)
                            next.forceActiveFocus();
                    }
                }
            }
        }
    }

    PerfDetail {
        Layout.fillWidth: true
        Layout.fillHeight: true
        cat: root.current
    }
}
