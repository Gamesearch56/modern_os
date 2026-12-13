// How tiles are arranged: Settings → Design → Windows sets the default
// (windows.layout), SUPER + SHIFT + L gives the focused workspace its own
// (windows.workspaceLayouts). Hyprland reads both on reload (general.lua).
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    readonly property var names: ["dwindle", "master", "scrolling"]
    readonly property string defaultLayout: root.names.indexOf(String(Config.windows.layout)) >= 0
        ? String(Config.windows.layout) : "dwindle"

    function layoutOf(id: int): string {
        const per = Config.windows.workspaceLayouts || ({});
        const v = String(per[String(id)] || "");
        return root.names.indexOf(v) >= 0 ? v : root.defaultLayout;
    }

    // Next arrangement for the focused workspace. Back at the default it
    // drops its own entry, so a later change of the default applies again.
    function cycle() {
        const ws = Hypr.focusedWorkspace;
        const id = ws ? Number(ws.id) : 0;
        if (!(id > 0))
            return;
        const cur = root.layoutOf(id);
        const next = root.names[(root.names.indexOf(cur) + 1) % root.names.length];
        const per = Object.assign({}, Config.windows.workspaceLayouts || ({}));
        if (next === root.defaultLayout)
            delete per[String(id)];
        else
            per[String(id)] = next;
        ConfigWrite.set("windows.workspaceLayouts", per);
        Notifications.toast(I18n.t("settings.layouts.toast", { id: id }), I18n.t("settings.layouts." + next), "");
    }

    IpcHandler {
        target: "layout"
        function cycle(): void {
            root.cycle();
        }
    }
}
