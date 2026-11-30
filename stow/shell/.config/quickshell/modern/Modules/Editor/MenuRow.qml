import QtQuick
import "../../Commons"
import "../../Widgets"
import "actions.js" as ActionList
import "../../Services"

// File, Edit, View — the classic notepad menus, in the window header.
// Each button owns its menu so the menu opens under that button.
Row {
    id: root

    property var actions: null
    property string current: ""
    readonly property bool anyOpen: root.current.length > 0
    readonly property string _recentSig: (EditorPrefs.recent || []).join("\n")

    spacing: Tokens.spacing.xs

    function closeAll() {
        root.current = "";
    }

    function itemsFor(menu: string): var {
        const base = ActionList.inMenu(menu);
        if (menu !== "file")
            return base;
        const recent = EditorPrefs.recent || [];
        if (!recent.length)
            return base;
        const out = base.slice();
        for (let i = 0; i < recent.length; i++) {
            const path = String(recent[i] || "");
            const slash = path.lastIndexOf("/");
            out.push({
                id: "recent:" + i,
                value: slash >= 0 ? path.slice(slash + 1) : path,
                icon: "text-x-generic",
                divider: i === 0
            });
        }
        return out;
    }

    Repeater {
        model: [
            { key: "editor.menu.file", menu: "file" },
            { key: "editor.menu.edit", menu: "edit" },
            { key: "editor.menu.view", menu: "view" }
        ]
        delegate: MButton {
            id: button
            required property var modelData
            kind: "text"
            key: modelData.key
            highlighted: menu.open
            onClicked: root.current = menu.open ? "" : button.modelData.menu

            Connections {
                target: root
                function onCurrentChanged() {
                    menu.open = root.current === button.modelData.menu;
                }
            }

            MActionMenu {
                id: menu
                // View is a set of switches. Leave it open so the next one
                // is one click. File and Edit still close after a command.
                stayOpen: button.modelData.menu === "view"
                actions: root.actions
                items: root._recentSig.length >= 0 ? root.itemsFor(button.modelData.menu) : []
                onOpenChanged: {
                    if (!open && root.current === button.modelData.menu)
                        root.current = "";
                }
            }
        }
    }
}
