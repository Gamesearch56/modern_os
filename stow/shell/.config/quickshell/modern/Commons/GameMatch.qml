pragma Singleton
// Same game test as stow/hypr modules/game_match.lua. Patterns come from
// config.json; Minecraft and Proton's xdg tag are recognized even when
// an older config.json still has the previous class list.
import Quickshell
import QtQuick

Singleton {
    id: root

    readonly property string _classSpec: {
        void Config.generation;
        const s = root._text("matchClass",
            "steam_app_.*|gamescope|.*\\.exe|ProjectZomboid.*|projectzomboid|LWJGL|lwjgl|wow|Wow|Warcraft.*|Minecraft.*");
        return s.indexOf("Minecraft") < 0 ? (s + "|Minecraft.*") : s;
    }
    readonly property string _titleSpec: {
        void Config.generation;
        return root._text("matchTitle",
            ".*\\.exe|Project Zomboid|World of Warcraft|Warcraft III|Warcraft 3|Diablo.*|Overwatch.*|Hearthstone|StarCraft.*|Call of Duty.*");
    }
    readonly property string _xdgSpec: {
        void Config.generation;
        const g = Config.gaming || {};
        if (g.matchXdgTag === undefined || g.matchXdgTag === null)
            return "proton-game";
        return String(g.matchXdgTag);
    }

    function _text(key: string, fallback: string): string {
        const g = Config.gaming || {};
        const v = g[key];
        return (typeof v === "string" && v.length) ? v : fallback;
    }

    function extraNames(): var {
        void Config.generation;
        const raw = (Config.gaming && Config.gaming.extraClasses) || [];
        const out = [];
        const n = raw.length || 0;
        for (let i = 0; i < n; i++) {
            const s = String(raw[i] || "");
            if (s.length)
                out.push(s);
        }
        return out;
    }

    function fields(win: var): var {
        const ipc = (win && win.lastIpcObject) || ({});
        return {
            cls: String((ipc && ipc.class) || (win && win.class) || ""),
            initial: String((ipc && (ipc.initialClass || ipc.initial_class)) || ""),
            title: String((win && win.title) || (ipc && ipc.title) || ""),
            initialTitle: String((ipc && (ipc.initialTitle || ipc.initial_title)) || ""),
            xdg: String((ipc && (ipc.xdgTag || ipc.xdg_tag)) || "")
        };
    }

    function _ident(v: string): string {
        const s = String(v || "");
        return s.length > 240 ? "" : s.toLowerCase();
    }

    function excluded(win: var): bool {
        const f = root.fields(win);
        const c = root._ident(f.cls || f.initial);
        const t = root._ident(f.title || f.initialTitle);
        // The page title is the window title. A video named like a game
        // must not take the browser's fullscreen button.
        if (c.indexOf("vivaldi") >= 0 || c.indexOf("chromium") >= 0 || c.indexOf("chrome") >= 0
                || c.indexOf("brave") >= 0 || c.indexOf("firefox") >= 0 || c.indexOf("librewolf") >= 0
                || c.indexOf("microsoft-edge") >= 0)
            return true;
        if (c === "steam" || c === "lutris" || c === "zenity" || c === "org.quickshell")
            return true;
        if (c.indexOf("quickshell") >= 0 || c.indexOf("heroic") >= 0
                || c.indexOf("steamwebhelper") >= 0 || c.indexOf("prismlauncher") >= 0)
            return true;
        if (c.indexOf("nautilus") >= 0 || c.indexOf("thunar") >= 0
                || c.indexOf("dolphin") >= 0 || c.indexOf("nemo") >= 0)
            return true;
        if (c === "agent.exe" || c.indexOf("agent.exe") >= 0)
            return true;
        if (c.indexOf("minecraft launcher") >= 0 || t.indexOf("minecraft launcher") >= 0)
            return true;
        const shell = {
            "explorer.exe": true, "wineboot.exe": true, "winedevice.exe": true,
            "plugplay.exe": true, "rpcss.exe": true, "svchost.exe": true,
            "services.exe": true, "conhost.exe": true, "rundll32.exe": true
        };
        if (shell[c])
            return true;
        if (t.length === 0 && /^steam_app_\d+$/.test(c))
            return true;
        const hay = c + "\n" + t;
        if (hay.indexOf("tradeskillmaster") >= 0)
            return true;
        if ((/battle\.net/.test(hay) || hay.indexOf("battlenet") >= 0
                || hay.indexOf("blizzard battle") >= 0) && hay.indexOf("warcraft") < 0)
            return true;
        return false;
    }

    function _compile(spec: var): var {
        const compiled = [];
        const alts = String(spec || "").split("|");
        for (let a = 0; a < alts.length && compiled.length < 32; a++) {
            const alt = alts[a];
            if (!alt.length || alt.length > 240)
                continue;
            const parts = [];
            let buf = "";
            for (let i = 0; i < alt.length; i++) {
                if (alt[i] === "." && alt[i + 1] === "*") {
                    if (buf.length) {
                        parts.push(buf);
                        buf = "";
                    }
                    parts.push(-1);
                    i++;
                } else if (alt[i] === "\\" && i + 1 < alt.length) {
                    buf += alt[i + 1];
                    i++;
                } else {
                    buf += alt[i];
                }
            }
            if (buf.length)
                parts.push(buf);
            compiled.push(parts);
        }
        return compiled;
    }

    function _matchParts(value: var, parts: var): bool {
        let pos = 0;
        let i = 0;
        while (i < parts.length) {
            let part = parts[i];
            if (part === -1) {
                i++;
                while (i < parts.length && parts[i] === -1)
                    i++;
                if (i >= parts.length)
                    return true;
                part = parts[i];
                if (i === parts.length - 1) {
                    const start = value.length - part.length;
                    return start >= pos && value.slice(start) === part;
                }
                const at = value.indexOf(part, pos);
                if (at < 0)
                    return false;
                pos = at + part.length;
            } else {
                if (value.slice(pos, pos + part.length) !== part)
                    return false;
                pos += part.length;
            }
            i++;
        }
        return pos === value.length;
    }

    function _matches(value: var, spec: var): bool {
        const v = String(value || "");
        const pattern = String(spec || "");
        if (!v.length || v.length > 240)
            return false;
        const compiled = root._compile(pattern);
        for (let i = 0; i < compiled.length; i++) {
            if (root._matchParts(v, compiled[i]))
                return true;
        }
        return false;
    }

    function _xdg(win: var): bool {
        if (!root._xdgSpec.length)
            return false;
        const f = root.fields(win);
        if (root._matches(f.xdg, root._xdgSpec))
            return true;
        const tags = (win && win.lastIpcObject && win.lastIpcObject.tags) || [];
        const n = tags.length || 0;
        for (let i = 0; i < n; i++) {
            const tag = tags[i];
            const name = typeof tag === "string" ? tag : String((tag && (tag.name || tag.tag)) || "");
            if (root._matches(name, root._xdgSpec))
                return true;
        }
        return false;
    }

    function isExtra(win: var): bool {
        const f = root.fields(win);
        const list = root.extraNames();
        for (let i = 0; i < list.length; i++) {
            if (list[i] === f.cls || list[i] === f.initial)
                return true;
        }
        return false;
    }

    function isGame(win: var): bool {
        if (!win || root.excluded(win))
            return false;
        if (root.isExtra(win) || root._xdg(win))
            return true;
        const f = root.fields(win);
        if (root._matches(f.cls, root._classSpec) || root._matches(f.initial, root._classSpec))
            return true;
        if (root._matches(f.title, root._titleSpec) || root._matches(f.initialTitle, root._titleSpec))
            return true;
        return false;
    }

    function openName(win: var): string {
        if (!root.isGame(win))
            return "";
        const f = root.fields(win);
        return f.title || f.initialTitle || f.cls || f.initial;
    }

    function display(win: var): string {
        const f = root.fields(win);
        return f.title || f.initialTitle || f.cls || f.initial;
    }

    function className(win: var): string {
        const f = root.fields(win);
        return f.cls || f.initial;
    }

    function candidates(list: var): var {
        void Config.generation;
        const out = [];
        const seen = {};
        const wins = list || [];
        for (let i = 0; i < wins.length; i++) {
            const win = wins[i];
            const name = root.className(win);
            if (!name.length || seen[name] || root.excluded(win))
                continue;
            if (root.isGame(win) && !root.isExtra(win))
                continue;
            seen[name] = true;
            out.push({
                className: name,
                label: root.display(win) || name,
                game: root.isGame(win),
                extra: root.isExtra(win)
            });
        }
        const extras = root.extraNames();
        for (let j = 0; j < extras.length; j++) {
            if (seen[extras[j]])
                continue;
            seen[extras[j]] = true;
            out.push({ className: extras[j], label: extras[j], game: true, extra: true });
        }
        return out;
    }
}
