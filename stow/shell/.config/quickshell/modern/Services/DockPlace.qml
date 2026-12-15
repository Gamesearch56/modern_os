import Quickshell
import QtQuick
import "../Commons"

// Where a dock drag is on the compositor's screen space. Owned by Dock,
// which forwards the calls the modules use.

QtObject {
    id: root

    function screenOrigin(screen: var): point {
        const mon = screen ? Hypr.monitorForScreen(screen) : null;
        const ipc = mon && mon.lastIpcObject ? mon.lastIpcObject : null;
        if (ipc && ipc.x !== undefined && ipc.y !== undefined)
            return Qt.point(Number(ipc.x), Number(ipc.y));
        // Before Hyprland has listed its monitors: the output's own place
        // (ShellScreen x/y). There is no virtualX, so every screen sat at 0,0.
        return Qt.point(screen ? Number(screen.x) || 0 : 0, screen ? Number(screen.y) || 0 : 0);
    }

    // A layer-shell window does not learn its place on the screen, so
    // mapToGlobal stays inside the window. The edge and margins rebuild
    // the compositor position the pointer events are missing.
    function layerToScreen(screen: var, edge: string, ml: real, mt: real, mr: real, mb: real, ww: real, wh: real, lx: real, ly: real): point {
        const o = root.screenOrigin(screen);
        const sw = screen ? screen.width : 0;
        const sh = screen ? screen.height : 0;
        let x = o.x + ml + lx;
        let y = o.y + mt + ly;
        if (edge === "bottom")
            y = o.y + Math.max(0, sh - mb - wh) + ly;
        else if (edge === "right")
            x = o.x + Math.max(0, sw - mr - ww) + lx;
        return Qt.point(x, y);
    }

    function _screenByName(name: string): var {
        const screens = Quickshell.screens;
        const key = String(name || "");
        for (let i = 0; i < screens.length; i++) {
            if (String(screens[i].name || "") === key)
                return screens[i];
        }
        return null;
    }

    // Items live under the backing window, which has no screen. The dock
    // row carries the output name. Without it a bottom strip is drawn at y=0.
    function panelScreenName(item: var): string {
        const s = root._panelScreen(item);
        return s ? String(s.name || "") : "";
    }

    function _panelScreen(item: var): var {
        let node = item;
        while (node) {
            const named = node.screenName ? root._screenByName(node.screenName) : null;
            if (named)
                return named;
            if (node.screen && Number(node.screen.height) > 0)
                return node.screen;
            node = node.parent;
        }
        // A full-screen layer (the launcher) names its output only on the
        // window: without this its drag was placed on the first monitor.
        const win = item && item.Window ? item.Window.window : null;
        return win && win.screen ? root._screenByName(win.screen.name) : null;
    }

    // How the last pointer was placed, for the drag log (Dock.trace).
    property string lastTrace: ""

    function pointerToScreen(item: var, edge: string, gx: real, gy: real): point {
        const win = item && item.Window ? item.Window.window : null;
        if (!win || !win.contentItem) {
            root.lastTrace = "no window, raw " + Math.round(gx) + "," + Math.round(gy);
            return Qt.point(gx, gy);
        }
        const zero = win.contentItem.mapToGlobal(0, 0);
        const m = win.margins;
        const strip = DockLayout.cross;
        // Last resort: the window's own place, where mapToGlobal knows it.
        const screen = root._panelScreen(item) || (zero.x || zero.y ? root.screenAt(zero.x, zero.y) : null);
        const p = root.layerToScreen(screen, edge,
            m ? Number(m.left) || 0 : 0, m ? Number(m.top) || 0 : 0,
            m ? Number(m.right) || 0 : 0, m ? Number(m.bottom) || 0 : 0,
            Number(win.width) || strip, Number(win.height) || strip,
            gx - zero.x, gy - zero.y);
        const o = root.screenOrigin(screen);
        const mon = screen ? Hypr.monitorForScreen(screen) : null;
        root.lastTrace = "window " + (win.screen ? win.screen.name : "?") + " panel " + (screen ? screen.name : "none")
            + " origin " + o.x + "," + o.y + " (ipc " + !!(mon && mon.lastIpcObject && mon.lastIpcObject.x !== undefined)
            + ", screen " + (screen ? screen.x + "," + screen.y : "-") + ") pointer " + Math.round(gx) + "," + Math.round(gy)
            + " zero " + Math.round(zero.x) + "," + Math.round(zero.y) + " size " + win.width + "x" + win.height
            + " -> " + Math.round(p.x) + "," + Math.round(p.y) + " on " + (root.screenAt(p.x, p.y) || {}).name
            + " focused " + Hypr.focusedMonitorName();
        return p;
    }

    function screenAt(x: real, y: real): var {
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++) {
            const s = screens[i];
            const o = root.screenOrigin(s);
            if (x >= o.x && y >= o.y && x < o.x + s.width && y < o.y + s.height)
                return s;
        }
        return screens.length ? screens[0] : null;
    }
}
