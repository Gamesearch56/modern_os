import Quickshell
import QtQuick
import "../../Commons"
import "../../Services"
import "../../Commons/settingsIndex.js" as SettingsIndex
import "../../Services/launcherFind.js" as Find

// The launcher's typed searches next to the apps: ":" emoji, "w " open
// windows, "/" files, "?" the web, and Settings pages for plain words.
// Each prefix comes from launcher.providers and can be turned off there.
// A prefixed query shows only its own rows (owns() is true).
QtObject {
    id: root

    readonly property var _p: (Config.launcher && Config.launcher.providers) || ({})

    function _on(name: string): bool {
        const p = root._p[name];
        return !p || p.enabled !== false;
    }

    function _prefix(name: string, fallback: string): string {
        const p = root._p[name];
        return p && typeof p.prefix === "string" && p.prefix.length ? p.prefix : fallback;
    }

    // [name, prefix] for every switched-on typed search.
    readonly property var hints: {
        const out = [];
        const all = [["calculator", "="], ["emoji", ":"], ["files", "/"], ["windows", "w "], ["websearch", "?"]];
        for (const [name, fallback] of all) {
            if (root._on(name))
                out.push({ name: name, prefix: root._prefix(name, fallback) });
        }
        return out;
    }

    // The "?" card in the field: [{ code, text }], e.g. ":heart", "Copy an emoji".
    readonly property var help: {
        const out = [];
        const rows = root.hints.slice();
        if (root._on("shell"))
            rows.push({ name: "shell", prefix: root._prefix("shell", ">") });
        for (const h of rows) {
            const example = I18n.t("launcher.help.example." + h.name);
            const sign = h.prefix.trim();
            out.push({ code: sign + (h.prefix.length > sign.length ? " " : "") + example,
                text: I18n.t("launcher.help." + h.name) });
        }
        return out;
    }

    function owns(text: string): bool {
        for (const h of root.hints) {
            if (h.name !== "calculator" && Find.body(text, h.prefix) !== null)
                return true;
        }
        return false;
    }

    function rows(text: string): var {
        void LauncherSources.emoji;
        void LauncherSources.files;
        void Taskbar.entries;
        const out = [];
        let q = null;
        if (root._on("emoji") && (q = Find.body(text, root._prefix("emoji", ":"))) !== null) {
            LauncherSources.wantEmoji();
            if (LauncherSources.emojiMissing || LauncherSources.emojiInstalling) {
                out.push({ id: "emoji:setup", kind: "emojiSetup", icon: "face-smile-symbolic", tint: true,
                    name: I18n.t(LauncherSources.emojiInstalling ? "launcher.emojiInstalling" : "launcher.emojiMissing"),
                    genericName: I18n.t(Passwd.canManage ? "launcher.emojiInstall" : "launcher.emojiAskAdmin") });
                return out;
            }
            for (const e of Find.searchEmoji(LauncherSources.emoji, q, 8))
                out.push({ id: "emoji:" + e.emoji, name: e.emoji + "   " + e.name, value: e.emoji,
                    genericName: I18n.t("launcher.copyEmoji"), icon: "face-smile-symbolic", tint: true, kind: "emoji" });
            return out;
        }
        if (root._on("windows") && (q = Find.body(text, root._prefix("windows", "w "))) !== null) {
            for (const w of Find.searchWindows(Taskbar.entries, q, 8))
                out.push({ id: "window:" + (w.address || w.title), name: w.title || w.cls,
                    genericName: I18n.t("launcher.switchToWindow"), icon: w.icon || "application-x-executable",
                    kind: "window", entry: w });
            return out;
        }
        if (root._on("files") && (q = Find.body(text, root._prefix("files", "/"))) !== null) {
            LauncherSources.findFiles(q);
            if (LauncherSources.fileQuery !== q)
                return out;
            for (const f of LauncherSources.files) {
                const slash = f.path.lastIndexOf("/");
                out.push({ id: "file:" + f.path, name: f.path.slice(slash + 1),
                    genericName: f.path.slice(0, slash).replace(Paths.home, "~"),
                    icon: f.dir ? "folder" : "text-x-generic", kind: "file", path: f.path, dir: f.dir });
            }
            return out;
        }
        if (root._on("websearch") && (q = Find.body(text, root._prefix("websearch", "?"))) !== null) {
            if (q.length)
                out.push({ id: "web:" + q, name: I18n.t("launcher.searchWeb", { query: q }),
                    genericName: I18n.t("launcher.searchWebHint"), icon: "web-browser", kind: "web", query: q });
            return out;
        }
        return out;
    }

    // Settings pages for a plain word ("dock", "Energie", "wifi").
    function pages(text: string): var {
        void Passwd.canManage;
        const hits = Find.settingsPages(SettingsIndex.ids, text,
            id => I18n.t("settings.sections." + id), SettingsIndex.matches,
            id => !(SettingsIndex.byId[id] && SettingsIndex.byId[id].adminOnly) || Passwd.canManage);
        return hits.map(h => ({ id: "page:" + h.id, name: h.title, section: h.id,
            genericName: I18n.t("launcher.settingsPage"),
            icon: (SettingsIndex.byId[h.id] && SettingsIndex.byId[h.id].icon) || "preferences-system",
            kind: "page" }));
    }

    // True when the row was handled here.
    function activate(item: var): bool {
        switch (item.kind) {
        case "emoji":
            Quickshell.clipboardText = String(item.value || "");
            break;
        case "emojiSetup":
            // Closes so the password prompt gets the keyboard.
            if (Passwd.canManage)
                LauncherSources.installEmoji();
            break;
        case "window":
            Taskbar.activate(item.entry);
            break;
        case "file":
            if (item.dir)
                Files.show(item.path, true);
            else
                LauncherSources.openFile(item.path);
            break;
        case "web":
            LauncherSources.openWeb(Config.launcher.searchUrl, item.query);
            break;
        case "page":
            Settings.openAt(item.section, "");
            break;
        default:
            return false;
        }
        Launcher.hide();
        return true;
    }
}
