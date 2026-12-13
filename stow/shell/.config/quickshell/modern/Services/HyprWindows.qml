// Window matching, focus, close. Host is the Hypr singleton.
// Raise/float helpers live in HyprRaise (line cap).
import Quickshell
import Quickshell.Hyprland
import QtQuick
import "../Commons"
import "shellWindows.js" as ShellWindows

QtObject {
    id: root

    property var host: null
    readonly property HyprAutostart autostart: HyprAutostart {
        windows: root
    }
    readonly property HyprRaise raise: HyprRaise {
        windows: root
    }

    // Quickshell omits 0x; Hyprland Lua needs address:0x… or moves are no-ops.
    function _addrHypr(address: string): string {
        let a = String(address || "").replace(/^address:/i, "").trim();
        if (!a.length)
            return "";
        if (a.toLowerCase().indexOf("0x") !== 0)
            a = "0x" + a;
        return a;
    }

    function _addrKey(address: string): string {
        return root._addrHypr(address).toLowerCase();
    }

    function focusWindow(address: string) {
        const addr = root._addrHypr(address);
        if (!addr.length)
            return;
        if (root.host._lua)
            root.host.dispatch("hl.dsp.focus({ window = \"address:" + addr + "\" })");
        else
            root.host.dispatch("focuswindow address:" + addr);
    }

    // special:background has no numeric id. Focusing a window there opens
    // the whole workspace, so mail, calendar, and WhatsApp appear together.
    function windowParked(toplevel: var): bool {
        if (!toplevel)
            return false;
        const ipc = toplevel.lastIpcObject || null;
        if (ipc && (ipc.hidden === true || ipc.mapped === false))
            return true;
        const spots = [toplevel.workspace, ipc && ipc.workspace];
        for (let i = 0; i < spots.length; i++) {
            const ws = spots[i];
            if (!ws || (typeof ws !== "object"))
                continue;
            const id = Number(ws.id);
            if (!Number.isNaN(id) && id < 0)
                return true;
            const name = String(ws.name || ws.address || "");
            if (name.indexOf("special:") === 0 || ws.type === "special")
                return true;
        }
        return false;
    }

    function activateWindow(address: string) {
        const addr = root._addrHypr(address);
        if (!addr.length)
            return;
        const t = root.toplevelByAddress(addr);
        const wsId = t && t.workspace ? Number(t.workspace.id) : 0;
        // A special workspace often has no numeric id. Focusing it opens
        // every parked app, and a plain focus leaves the window there.
        const parked = !t || root.windowParked(t) || !(wsId > 0);
        // The script fades in place. A plain move slides the window in
        // from its tile on the background workspace.
        if (parked && root.host._lua) {
            const fw = root.host.focusedWorkspace;
            const id = (fw && Number(fw.id) > 0) ? Number(fw.id) : 1;
            Quickshell.execDetached([Paths.script("background-raise.sh"), addr, String(id)]);
            return;
        }
        if (parked) {
            root.moveToCurrentWorkspace(addr);
            root.focusWindow(addr);
            return;
        }
        if (wsId > 0)
            root.host.focusWorkspace(wsId);
        root.focusWindow(addr);
    }

    function _overlayTitle(title: string): bool {
        return String(title || "") === "modern.overview";
    }

    function _windowTitle(toplevel: var, ipc: var): string {
        return String((ipc && (ipc.title || ipc.initialTitle)) || (toplevel && toplevel.title) || "");
    }

    // Shell-hosted apps share the bar's window class. They still occupy
    // a workspace; only untitled chrome is skipped.
    function isShellChrome(toplevel: var): bool {
        if (!toplevel)
            return false;
        const ipc = toplevel.lastIpcObject || ({});
        return ShellWindows.isChrome(String(ipc.class || toplevel.class || ""),
            root._windowTitle(toplevel, ipc));
    }

    function isWorkspaceToplevel(toplevel: var): bool {
        if (!toplevel)
            return false;
        const ipc = toplevel.lastIpcObject || ({});
        if (root.isShellChrome(toplevel) || root._overlayTitle(root._windowTitle(toplevel, ipc)))
            return false;
        const wsId = Number(toplevel.workspace?.id ?? ipc.workspace?.id ?? ipc.workspace);
        return wsId > 0 && ipc.hidden !== true && ipc.mapped !== false;
    }

    function moveToCurrentWorkspace(address: string) {
        const fw = root.host.focusedWorkspace;
        const id = (fw && Number(fw.id) > 0) ? Number(fw.id) : 1;
        root.moveWindowToWorkspace(address, id, true);
    }

    function moveWindowToWorkspace(address: string, id: int, follow: bool) {
        const n = Number(id);
        if (n <= 0 || !root.host)
            return;
        root.host._pinWorkspace(n);
        const addr = root._addrHypr(address);
        const win = addr.length ? ", window = \"address:" + addr + "\"" : "";
        // Hyprland follows the window unless told not to; follow false
        // leaves the user where they are.
        const fol = follow === true ? ", follow = true" : follow === false ? ", follow = false" : "";
        const legacy = follow === false ? "movetoworkspacesilent " : "movetoworkspace ";
        if (root.host._lua)
            root.host.dispatch("hl.dsp.window.move({ workspace = " + n + fol + win + " })");
        else if (addr.length)
            root.host.dispatch(legacy + n + ",address:" + addr);
        else
            root.host.dispatch("movetoworkspace " + n);
    }

    function moveToBackground(address: string) {
        const addr = root._addrHypr(address);
        if (!addr.length)
            return;
        // The script closes special:background before the move. A bare
        // move onto an open special workspace leaves the window on screen.
        if (root.host._lua) {
            Quickshell.execDetached([Paths.script("background-move.sh"), addr]);
            return;
        }
        root.host.dispatch("movetoworkspacesilent special:background,address:" + addr);
    }

    function raiseDesktop(desktopId: string): bool {
        return root.raise.raiseDesktop(desktopId);
    }

    function raiseApp(desktopId: string, appName: string, onMiss: var): bool {
        return root.raise.raiseApp(desktopId, appName, onMiss);
    }

    function raiseDesktopOrLaunch(desktopId: string, entry: var): bool {
        return root.raise.raiseDesktopOrLaunch(desktopId, entry);
    }

    function toplevelByAddress(address: string): var {
        const addr = root._addrKey(address);
        if (!addr.length)
            return null;
        const list = Hyprland.toplevels?.values ?? [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && root._addrKey(list[i].address) === addr)
                return list[i];
        }
        return null;
    }

    function isAutostartWindow(toplevel: var): bool {
        return autostart.isAutostartWindow(toplevel);
    }

    function hideAutostart(address: string): bool {
        return autostart.hide(address);
    }

    function closeFocused(): string {
        const t = Hyprland.focusedToplevel;
        if (!t)
            return "false";
        const addr = String(t.address || "");
        if (!addr.length)
            return "false";
        if (root.hideAutostart(addr))
            return "hidden";
        return "false";
    }

    function autostartIdOf(toplevel: var): string {
        return autostart.idOf(toplevel);
    }

    // Close the toplevel. Skips the autostart park used by a first close.
    function dismissWindow(address: string) {
        const addr = root._addrHypr(address);
        if (!addr.length)
            return;
        const t = root.toplevelByAddress(addr);
        if (t && t.wayland && t.wayland.close) {
            t.wayland.close();
            return;
        }
        if (root.host._lua)
            root.host.dispatch("hl.dsp.window.close({ window = 'address:" + addr + "' })");
        else
            root.host.dispatch("closewindow address:" + addr);
    }

    function closeWindow(address: string) {
        if (root.hideAutostart(address))
            return;
        root.dismissWindow(address);
    }

    function killWindow(address: string) {
        if (root.hideAutostart(address))
            return;
        root.forceKillWindow(address);
    }

    // Bypass park — Settings Autostart remove only.
    function forceKillWindow(address: string) {
        const addr = root._addrHypr(address);
        if (!addr.length || !root.host)
            return;
        if (root.host._lua)
            root.host.dispatch("hl.dsp.window.kill({ window = 'address:" + addr + "' })");
        else
            root.host.dispatch("killwindow address:" + addr);
    }

    function forceKillAutostart(desktopId: string): int {
        return autostart.forceKillDesktop(desktopId);
    }

    function windowOnScreen(toplevel: var, screen: var): bool {
        const mon = root.host.monitorForScreen(screen);
        if (!mon || !toplevel)
            return true;
        const ipc = toplevel.lastIpcObject;
        const wsId = toplevel.workspace ? Number(toplevel.workspace.id) : 0;
        const hidden = !!(ipc && (ipc.hidden === true || ipc.mapped === false));
        if (ipc && ipc.monitor !== undefined && ipc.monitor !== null && ipc.monitor !== "") {
            const mid = Number(ipc.monitor);
            if (!Number.isNaN(mid) && mid < 0)
                return root._taskbarOnFocused(screen);
            if (!Number.isNaN(mid) && mon.id !== undefined && Number(mon.id) === mid)
                return true;
            return String(ipc.monitor) === String(mon.name);
        }
        if (hidden || wsId < 0)
            return root._taskbarOnFocused(screen);
        return root.host._onMonitor(toplevel.workspace, mon);
    }

    function _taskbarOnFocused(screen: var): bool {
        const name = screen && screen.name ? String(screen.name) : "";
        return !name.length || name === root.host.focusedMonitorName();
    }

    function toggleFloating(address: string) { root.raise.toggleFloating(address); }
    function toggleFullscreen(address: string) { root.raise.toggleFullscreen(address); }
    function toggleSplit(address: string) { root.raise.toggleSplit(address); }
}
