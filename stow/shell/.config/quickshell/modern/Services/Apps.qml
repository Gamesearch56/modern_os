// Default-app launcher. Roles come from config apps.defaults.
// DesktopEntries lookup lives here so Modules never spawn processes.
pragma Singleton

import Quickshell
import QtQuick
import "../Commons"
import "fileManager.js" as FileManager
import "appEntries.js" as AppEntries

Singleton {
    id: root

    readonly property var defaults: Config.apps?.defaults ?? ({})

    AppsIcons {
        id: icons
    }

    function allEntries(): var {
        return root._list("");
    }

    function entriesFor(role: string): var {
        return root._list(role || "");
    }

    function _stem(id: string): string {
        return String(id || "").replace(/\.desktop$/, "").toLowerCase();
    }

    function _list(role: string): var {
        void AppsPrune.rev;
        const entries = DesktopEntries.applications.values;
        const keep = {};
        if (role.length > 0) {
            const cur = root.desktopId(role);
            if (cur)
                keep[root._stem(cur)] = cur;
            const fb = root._fallbackIds(role) || [];
            for (let i = 0; i < fb.length; i++) {
                const stem = root._stem(fb[i]);
                if (stem && keep[stem] === undefined)
                    keep[stem] = fb[i];
            }
        }
        const out = [];
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i];
            const stem = root._stem(e.id || e.name);
            const pinned = !!(keep[stem]);
            if (e.noDisplay && !pinned)
                continue;
            if (role.length > 0 && !DesktopRoles.matches(role, e.categories, e.name, e.genericName, e.id, keep))
                continue;
            const value = pinned ? (keep[stem] || e.id || e.name) : (e.id || e.name);
            out.push({ value: value, titleValue: e.name || e.id,
                iconName: icons.resolve(String(e.icon || e.startupClass || e.id || value)),
                _exec: String(e.execString || "") });
        }
        // Fallback ids that are not installed are not choices. Listing
        // them made every unofficial client look like a default app.
        const kept = AppEntries.pick(out);
        kept.sort((a, b) => a.titleValue.localeCompare(b.titleValue));
        return kept;
    }

    // An empty string is "no app". A missing key still uses the fallback.
    function _none(role: string): bool {
        const d = root.defaults || ({});
        return d[role] === "";
    }

    function desktopId(role: string): string {
        if (root._none(role))
            return "";
        const cur = String((root.defaults || ({}))[role] || "");
        if (cur.length)
            return cur;
        return DefaultApps.desktop(role);
    }

    function entryFor(role: string): var {
        if (root._none(role))
            return null;
        const configured = root._entryById(root.desktopId(role));
        if (configured)
            return configured;
        return root._entryFromIds(root._fallbackIds(role));
    }

    function displayName(role: string): string {
        if (root._none(role))
            return "";
        const e = root.entryFor(role);
        if (e && e.name)
            return String(e.name);
        const id = root.desktopId(role);
        if (id.length)
            return root.labelForId(id);
        const fb = root._fallbackIds(role) || [];
        if (fb.length)
            return root.labelForId(fb[0]);
        return "";
    }

    function labelForId(id: string): string {
        const e = root._entryById(id);
        if (e?.name)
            return String(e.name);
        return DesktopShortcuts.nameFor(id) || String(id || "").replace(/\.desktop$/, "");
    }

    function iconForId(id: string): string {
        const e = root._entryById(id);
        if (e)
            return icons.resolve(String(e.icon || e.startupClass || e.id || id));
        return icons.resolve(id);
    }

    function resolveIcon(hint: string): string {
        return icons.resolve(hint);
    }

    function displayNameForHint(hint: string): string { return icons.nameForHint(hint); }

    function launch(role: string): bool {
        if (root._none(role))
            return false;
        try {
            const e = root.entryFor(role);
            const id = String((e && (e.id || e.name)) || root.desktopId(role) || "");
            if (id.length && Hypr.raiseDesktopOrLaunch(id, e))
                return true;
            if (e?.execute) {
                e.execute();
                return true;
            }
            const fallback = root._fallback(role);
            if (fallback) {
                Quickshell.execDetached([Paths.script("launch-exec.sh")].concat(fallback));
                return true;
            }
            Logger.warn("Apps", "no desktop entry for role " + role);
            return false;
        } catch (err) {
            Logger.error("Apps", String(err));
            return false;
        }
    }

    function _entryById(id: string): var {
        if (!id)
            return null;
        const entries = DesktopEntries.applications.values;
        const needle = id.replace(/\.desktop$/, "").toLowerCase();
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i];
            const eid = String(e.id || "").replace(/\.desktop$/, "").toLowerCase();
            if (eid === needle || String(e.id || "") === id)
                return e;
        }
        return null;
    }

    function _entryFromIds(ids: var): var {
        const list = ids || [];
        for (let i = 0; i < list.length; i++) {
            const e = root._entryById(list[i]);
            if (e)
                return e;
        }
        return null;
    }

    function _fallbackIds(role: string): var {
        if (role === "calendar")
            return ["proton-calendar.desktop", "proton-calendar", "proton-mail.desktop", "gnome-calendar.desktop", "org.gnome.Calendar.desktop", "kalendar.desktop", "org.kde.kalendar.desktop", "org.kde.korganizer.desktop"];
        if (role === "mail")
            return ["proton-mail.desktop", "proton-mail", "org.proton.Mail.desktop", "thunderbird.desktop", "org.mozilla.Thunderbird.desktop"];
        if (role === "communication")
            return ["whatsapp.desktop"];
        const shipped = DefaultApps.ids(role);
        if (shipped.length)
            return shipped;
        if (role === "fileManager")
            return ["modern.files.desktop", "modern.files"];
        return [];
    }

    function _fallback(role: string): var {
        if (role === "browser")
            return ["vivaldi"];
        if (role === "fileManager")
            return ["qs", "-c", "modern", "ipc", "call", "files", "open", ""];
        if (role === "terminal")
            return ["kitty"];
        const argv = DefaultApps.launchArgv(role);
        if (argv.length)
            return argv;
        if (role === "mail")
            return ["xdg-open", "https://mail.proton.me"];
        return null;
    }

    function launchBackground(desktopId: string): bool {
        const name = String(desktopId || "").replace(/\.desktop$/, "");
        if (!name.length)
            return false;
        Quickshell.execDetached([Paths.modernLaunch, "--background", name]);
        return true;
    }

    function launchId(desktopId: string): bool {
        const name = String(desktopId || "").replace(/\.desktop$/, "");
        if (!name.length)
            return false;
        Quickshell.execDetached([Paths.modernLaunch, "--raise", name]);
        return true;
    }

    // appId: the window's class (the program's desktop id), so its start
    // ends when it is up and the dock and Overview show it as itself.
    function runInTerminal(argv: var, appId: string): bool {
        const args = argv || [];
        if (args.length === 0)
            return false;
        try {
            const id = String(root.desktopId("terminal") || "").replace(/\.desktop$/, "").toLowerCase();
            const cls = String(appId || "").length ? ["--class", String(appId)] : [];
            let cmd = [];
            if (id.indexOf("foot") !== -1)
                cmd = ["foot"].concat(cls.length ? ["--app-id=" + cls[1]] : []).concat(args);
            else if (id.indexOf("alacritty") !== -1)
                cmd = ["alacritty"].concat(cls, ["-e"], args);
            else if (id.indexOf("wezterm") !== -1)
                cmd = ["wezterm", "start"].concat(cls, ["--"], args);
            else if (id.indexOf("kitty") !== -1 || id.length === 0)
                cmd = ["kitty"].concat(cls, ["-e"], args);
            else
                cmd = [id.split(".").pop() || id, "-e"].concat(args);
            Quickshell.execDetached([Paths.script("launch-exec.sh")].concat(cmd));
            return true;
        } catch (err) {
            Logger.error("Apps", String(err));
            return false;
        }
    }

    function openFolder(dir: string): bool {
        try {
            if (!dir || dir.length === 0)
                return false;
            Quickshell.execDetached(["mkdir", "-p", dir]);
            Quickshell.execDetached(FileManager.argv(root.desktopId("fileManager"), dir, false));
            return true;
        } catch (err) {
            Logger.error("Apps", String(err));
            return false;
        }
    }

    function openInFileManager(path: string): bool {
        try {
            const p = FileManager.localPath(path);
            if (!p.length)
                return false;
            Quickshell.execDetached(FileManager.argv(root.desktopId("fileManager"), p, true));
            return true;
        } catch (err) {
            Logger.error("Apps", String(err));
            return false;
        }
    }

    function openPath(path: string): bool {
        try {
            const p = FileManager.localPath(path);
            if (!p.length)
                return false;
            Quickshell.execDetached([Paths.script("files-open.sh"), p]);
            return true;
        } catch (err) {
            Logger.error("Apps", String(err));
            return false;
        }
    }
}
