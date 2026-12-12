// Close of general.autostart apps hides them on special:background.
import Quickshell.Hyprland
import QtQuick
import "../Commons"

QtObject {
    id: root

    property var windows: null

    function _norm(s: string): string {
        return String(s || "").replace(/\.desktop$/i, "").toLowerCase()
            .replace(/[-_]?url[-_]?handler$/i, "").replace(/[\s._-]+/g, "");
    }

    function _stem(id: string): string {
        return String(id || "").replace(/\.desktop$/i, "");
    }

    // URL tokens without requiring a vivaldi* class prefix.
    function _urlTokens(needle: string, fieldn: string): bool {
        if (!needle.length || !fieldn.length)
            return false;
        // protonmail, not mail: tradeskillmaster contains "mail" and was
        // raised as the Proton Mail window.
        if (needle.indexOf("protonmail") !== -1
                && (fieldn.indexOf("mailproton") !== -1 || fieldn.indexOf("mailprotonme") !== -1))
            return true;
        if (needle.indexOf("protoncalendar") !== -1
                && (fieldn.indexOf("calendarproton") !== -1 || fieldn.indexOf("calendarprotonme") !== -1))
            return true;
        if (needle.indexOf("whatsapp") !== -1
                && (fieldn.indexOf("whatsapp") !== -1 || fieldn.indexOf("webwhatsapp") !== -1))
            return true;
        // Any other Proton web app: proton-drive is drive.proton.me,
        // proton-pass pass.proton.me (vivaldi-drive.proton.me__-Default).
        const proton = /^proton([a-z]{3,})$/.exec(needle);
        if (proton && fieldn.indexOf(proton[1] + "protonme") !== -1)
            return true;
        return false;
    }

    function _fieldMatches(raw: var, desktopId: string): bool {
        const needle = root._norm(desktopId);
        const fieldn = root._norm(String(raw || ""));
        if (!needle.length || !fieldn.length)
            return false;
        // Proton and umu games (Battle.net, WoW) carry steam_app_… classes:
        // they are not the Steam client, so Steam's dock dot stays off.
        if (/^steam_(app|proton)/i.test(String(raw || "")) && fieldn !== needle)
            return false;
        if (root._urlTokens(needle, fieldn))
            return true;
        if (fieldn === needle)
            return true;
        // Needle inside field only — reverse match yanked unrelated windows.
        if (needle.length >= 5 && fieldn.indexOf(needle) !== -1)
            return true;
        return false;
    }

    function _fields(toplevel: var): var {
        if (!toplevel)
            return [];
        const ipc = toplevel.lastIpcObject || ({});
        // lastIpcObject stays empty for a window opened after the last
        // refreshToplevels(); the Wayland app id is always there.
        const appId = toplevel.wayland ? toplevel.wayland.appId : "";
        return [
            ipc.class, ipc.initialClass, appId, toplevel.initialClass,
            ipc.title, toplevel.title, ipc.initialTitle, toplevel.initialTitle
        ];
    }

    function matchesDesktop(toplevel: var, desktopId: string): bool {
        if (!toplevel || !String(desktopId || "").length)
            return false;
        const fields = root._fields(toplevel);
        for (let k = 0; k < fields.length; k++) {
            if (root._fieldMatches(fields[k], desktopId))
                return true;
        }
        return false;
    }

    // Class fields only: a browser tab titled "Steam" is not Steam.
    function matchesDesktopClass(toplevel: var, desktopId: string): bool {
        if (!toplevel || !String(desktopId || "").length)
            return false;
        const all = root._fields(toplevel);
        // A window inside the shell (Files) has the shell's class and
        // its desktop id as the exact title.
        const id = String(desktopId).replace(/\.desktop$/i, "").toLowerCase();
        if (all.slice(4).some(f => String(f || "").toLowerCase() === id))
            return true;
        return all.slice(0, 4).some(f => root._fieldMatches(f, desktopId));
    }

    function isAutostartDesktop(desktopId: string): bool {
        const list = Config.general.autostart || [];
        const want = root._norm(desktopId);
        if (!want.length || list.length === 0)
            return false;
        for (let j = 0; j < list.length; j++) {
            if (root._norm(list[j]) === want)
                return true;
        }
        return false;
    }

    function idOf(toplevel: var): string {
        const list = Config.general.autostart || [];
        if (!toplevel)
            return "";
        for (let j = 0; j < list.length; j++) {
            if (root.matchesDesktop(toplevel, list[j]))
                return root._stem(list[j]);
        }
        return "";
    }

    function isAutostartWindow(toplevel: var): bool {
        const list = Config.general.autostart || [];
        if (!toplevel || list.length === 0)
            return false;
        for (let j = 0; j < list.length; j++) {
            if (root.matchesDesktop(toplevel, list[j]))
                return true;
        }
        return false;
    }

    function hide(address: string): bool {
        const win = root.windows;
        if (!win)
            return false;
        const addr = win._addrHypr ? win._addrHypr(address) : String(address || "").replace(/^address:/i, "");
        if (!addr.length)
            return false;
        const t = win.toplevelByAddress(addr);
        if (!t || !root.isAutostartWindow(t))
            return false;
        win.moveToBackground(addr);
        return true;
    }

    // Settings Autostart close — real kill, bypass park.
    function forceKillDesktop(desktopId: string): int {
        const win = root.windows;
        if (!win)
            return 0;
        const id = root._stem(desktopId);
        if (!id.length)
            return 0;
        const list = Hyprland.toplevels?.values ?? [];
        let n = 0;
        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            if (!t || !root.matchesDesktop(t, id))
                continue;
            const addr = String(t.address || "").replace(/^address:/i, "");
            if (!addr.length)
                continue;
            win.forceKillWindow(addr);
            n++;
        }
        return n;
    }
}
