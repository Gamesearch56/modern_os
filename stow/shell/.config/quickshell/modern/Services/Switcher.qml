// Alt+Tab: switch between open windows. Hyprland binds Alt+Tab /
// Alt+Shift+Tab to `next` / `prev` and the release of Alt to `commit`
// (stow/hypr/.config/hypr/modules/keybinds.lua). A quick Alt+Tab goes
// straight to the last used window; holding Alt opens the Overview
// (SUPER+Tab) on that window, Tab steps through it, letting go switches.
pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import "../Commons"
import "switcherOrder.js" as Order

Singleton {
    id: root

    // Switching is under way (Alt still held); the Overview shows after a beat.
    property bool active: false
    property int index: 0
    property var windows: []

    property bool _reveal: false
    property var _recent: []

    function next() {
        root._move(1);
    }

    function prev() {
        root._move(-1);
    }

    function _move(delta: int) {
        if (!root.active) {
            root._begin(delta > 0);
            return;
        }
        if (root._reveal) {
            Overview.stepRequested(delta);
            return;
        }
        root.index = Order.step(root.index, root.windows.length, delta);
    }

    function _begin(forward: bool) {
        const list = root._collect();
        if (!list.length)
            return;
        root.windows = list;
        root.index = Order.startIndex(list.length, forward);
        root._reveal = false;
        root.active = true;
        revealTimer.restart();
    }

    // Alt released: go to the chosen window.
    function commit() {
        if (!root.active)
            return;
        const shown = root._reveal;
        const win = root.windows[root.index];
        root._end();
        if (shown) {
            Overview.activateRequested();
            return;
        }
        const addr = win && win.address ? String(win.address) : "";
        if (addr.length)
            Hypr.activateWindow(addr);
    }

    function cancel() {
        root._end();
    }

    function _end() {
        revealTimer.stop();
        root.active = false;
        root._reveal = false;
    }

    // Holding Alt: open the Overview on the window picked so far.
    function _show() {
        const win = root.windows[root.index];
        Overview.selectAddress = win && win.address ? String(win.address) : "";
        root._reveal = true;
        Overview.present();
    }

    function _collect(): var {
        const all = Hypr.toplevelList || [];
        const out = [];
        for (let i = 0; i < all.length; i++) {
            const t = all[i];
            if (!Hypr.isWorkspaceToplevel(t))
                continue;
            const ipc = t.lastIpcObject || ({});
            out.push({ address: String(t.address || ""), history: Number(ipc.focusHistoryID ?? -1), toplevel: t });
        }
        return Order.order(out, root._recent).map(x => x.toplevel);
    }

    // A tap of Alt+Tab never flashes the Overview.
    Timer {
        id: revealTimer
        interval: Motion.switcherRevealMs
        onTriggered: root._show()
    }

    // Esc, a click or SUPER+Tab closed the Overview: switching is over.
    Connections {
        target: Overview
        function onOpenChanged() {
            if (!Overview.open && root._reveal)
                root._end();
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event && event.name === "activewindowv2")
                root._recent = Order.touch(root._recent, String(event.data || ""));
        }
    }

    IpcHandler {
        target: "switcher"
        function next(): void {
            root.next();
        }
        function prev(): void {
            root.prev();
        }
        function commit(): void {
            root.commit();
        }
        function cancel(): void {
            root.cancel();
        }
    }
}
