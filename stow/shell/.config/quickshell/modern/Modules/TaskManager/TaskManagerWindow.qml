import Quickshell
import QtQuick
import QtQuick.Layouts
import "../../Commons"
import "../../Widgets"
import "../../Services"

// The Taskmanager window: the two pages on the left, the page on the
// right, and the confirm step before an app is ended.
FloatingWindow {
    id: win

    title: I18n.t("taskManager.title")
    color: "transparent"
    implicitWidth: Tokens.window.taskManagerWidth
    implicitHeight: Tokens.window.taskManagerHeight
    minimumSize: Qt.size(Tokens.spacing.xxl * 20, Tokens.spacing.xxl * 14)

    onClosed: Qt.quit()
    // The keyboard starts in the side list, so arrows work right away.
    Component.onCompleted: Qt.callLater(() => nav.focusCurrent())

    // Two short page names: a narrower side list than Settings' leaves
    // the graphs and the app columns the room.
    readonly property real navWidth: Tokens.spacing.xxl * 6 + Tokens.spacing.lg + Tokens.spacing.xxs // 210

    MWindowShell {
        id: shell
        anchors.fill: parent
        titleKey: "taskManager.title"
        iconName: "modern-taskmanager-symbolic"
        titleColumnWidth: win.navWidth
        chromeOpacity: 1
        busy: !TaskManagerStats.ready
        onClosed: Qt.quit()

        RowLayout {
            spacing: Tokens.spacing.lg

            MPane {
                Layout.preferredWidth: win.navWidth
                Layout.fillHeight: true

                Nav {
                    id: nav
                    anchors.fill: parent
                    onContentRequested: TaskManager.page === "apps" ? appsPage.focusFirst() : perfPage.focusFirst()
                }
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: TaskManager.page === "apps" ? 1 : 0

                PerfPage {
                    id: perfPage
                    onNavRequested: nav.focusCurrent()
                }
                AppsPage {
                    id: appsPage
                    onNavRequested: nav.focusCurrent()
                }
            }
        }
    }

    MDialog {
        id: ask
        parent: win.contentItem
        anchors.fill: parent
        // Kept while the card fades out after pending is cleared.
        property string heldName: ""
        open: TaskManager.pending !== null
        onOpenChanged: {
            if (ask.open)
                ask.heldName = String(TaskManager.pending.title || "");
        }
        titleKey: "taskManager.apps.confirmTitle"
        titleParams: ({ name: ask.heldName })
        bodyKey: "taskManager.apps.confirmBody"
        bodyParams: ({ name: ask.heldName })
        confirmKey: "taskManager.apps.end"
        destructive: true
        onConfirmed: TaskManager.confirm()
        onCancelled: TaskManager.cancel()
    }

    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (TaskManager.pending !== null) {
                TaskManager.cancel();
                return;
            }
            Qt.quit();
        }
    }
    Shortcut {
        sequence: "Ctrl+1"
        onActivated: {
            TaskManager.page = "performance";
            Qt.callLater(() => nav.focusCurrent());
        }
    }
    Shortcut {
        sequence: "Ctrl+2"
        onActivated: {
            TaskManager.page = "apps";
            Qt.callLater(() => nav.focusCurrent());
        }
    }
}
