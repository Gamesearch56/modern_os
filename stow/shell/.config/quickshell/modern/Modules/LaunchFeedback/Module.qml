import Quickshell
import Quickshell.Wayland
import QtQuick
import "../../Commons"
import "../../Services"

// A small pill per opening program, centred at the screen edge across
// from the bar, on the focused monitor: the program's icon, "Opening
// {name}…" and a spinner in the primary color. A pinned program on a
// visible dock already bounces there, so it gets no pill. The pills
// let every click through. See AppLaunch for when a start ends.
Scope {
    id: root

    readonly property string edge: BarLayout.position === "bottom" ? "top" : "bottom"
    readonly property bool _dockShown: DockLayout.enabled && !DockLayout.autoHide

    // id -> leaving, kept a little past the end so a pill can fade out.
    ListModel {
        id: pills
    }

    function _shown(p: var): bool {
        return !(root._dockShown && Dock.isPinned(p.id));
    }

    function _index(id: string): int {
        for (let i = 0; i < pills.count; i++) {
            if (pills.get(i).launchId === id)
                return i;
        }
        return -1;
    }

    function _sync() {
        const now = AppLaunch.pending;
        for (const p of now) {
            if (root._shown(p) && root._index(p.id) < 0)
                pills.append({ launchId: p.id, name: p.name, icon: p.icon, leaving: false });
        }
        for (let i = 0; i < pills.count; i++) {
            const id = pills.get(i).launchId;
            if (!now.some(p => p.id === id))
                pills.setProperty(i, "leaving", true);
        }
    }

    function drop(id: string) {
        const i = root._index(id);
        if (i >= 0)
            pills.remove(i);
    }

    Connections {
        target: AppLaunch
        function onPendingChanged() {
            root._sync();
        }
    }

    function _focusedScreen(): var {
        const n = Hypr.focusedMonitorName();
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === n)
                return screens[i];
        }
        return screens.length ? screens[0] : null;
    }

    PanelWindow {
        id: win
        visible: pills.count > 0
        screen: root._focusedScreen()
        color: "transparent"
        implicitWidth: Math.max(1, stack.implicitWidth)
        implicitHeight: Math.max(1, stack.implicitHeight)
        anchors.top: root.edge === "top"
        anchors.bottom: root.edge === "bottom"
        exclusionMode: ExclusionMode.Ignore
        aboveWindows: true
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "modern-launch"
        // Purely a sign: clicks reach whatever is under it.
        mask: Region {}
        margins.top: root.edge === "top" ? DockLayout.screenGap * 2 : 0
        margins.bottom: root.edge === "bottom"
            ? DockLayout.screenGap * 2 + (root._dockShown && DockLayout.position === "bottom" ? DockLayout.cross : 0) : 0

        Column {
            id: stack
            spacing: Tokens.spacing.sm

            Repeater {
                model: pills

                delegate: LaunchPill {
                    required property string launchId
                    required property string name
                    required property string icon
                    required property bool leaving
                    anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
                    appName: name
                    appIcon: icon
                    slow: AppLaunch.pending.some(p => p.id === launchId && p.slow)
                    closing: leaving
                    onGone: root.drop(launchId)
                }
            }
        }
    }
}
