// Path classifiers for ConfigWrite. Kept out of the singleton so
// ConfigWrite.qml stays under the lint-layers line cap.
import QtQuick
import "../Commons"

QtObject {
    id: root

    function hyprPath(path: string): bool {
        const roots = ["input", "keybinds", "windows", "windowRules", "design", "monitors", "gaming", "motion"];
        for (let i = 0; i < roots.length; i++) {
            const r = roots[i];
            if (path === r || path.indexOf(r + ".") === 0)
                return true;
        }
        return false;
    }

    function chromePath(path: string): bool {
        if (path === "typography" || path.indexOf("typography.") === 0)
            return true;
        if (path === "motion" || path.indexOf("motion.") === 0)
            return true;
        const keys = [
            "design.cornerRounding", "design.transparency",
            "design.cursorTheme", "design.cursorSize", "design.iconTheme"
        ];
        for (let i = 0; i < keys.length; i++) {
            if (path === keys[i])
                return true;
        }
        return false;
    }

    function cursorPath(path: string): bool {
        return path === "design" || path === "design.cursorTheme"
            || path === "design.cursorSize";
    }

    function mimePath(path: string): bool {
        return path === "apps.defaults"
            || path.indexOf("apps.defaults.videoPlayer") === 0
            || path.indexOf("apps.defaults.imageViewer") === 0
            || path.indexOf("apps.defaults.textEditor") === 0
            || path.indexOf("apps.defaults.fileManager") === 0
            || path.indexOf("apps.defaults.mail") === 0
            || path.indexOf("apps.defaults.browser") === 0;
    }

    function applyFlags(target, items) {
        target._restoreReloadHypr = false;
        target._restoreChrome = false;
        target._restoreMonitors = false;
        target._restoreKeyboard = false;
        target._restoreSessionChrome = false;
        target._restoreCursor = false;
        target._restoreMime = false;
        const out = [];
        const list = items || [];
        for (let i = 0; i < list.length; i++) {
            const p = String(list[i]);
            out.push(p);
            if (root.hyprPath(p))
                target._restoreReloadHypr = true;
            if (p === "monitors" || p.indexOf("monitors.") === 0)
                target._restoreMonitors = true;
            if (p === "input.kbLayout" || p === "input.kbVariant")
                target._restoreKeyboard = true;
            if (p.indexOf("language.") === 0)
                target._restoreSessionChrome = true;
            if (root.chromePath(p) || p === "design" || p === "typography")
                target._restoreChrome = true;
            if (root.cursorPath(p))
                target._restoreCursor = true;
            if (root.mimePath(p))
                target._restoreMime = true;
        }
        return out;
    }

    function covers(items, path) {
        const list = items || [];
        const p = String(path || "");
        for (let i = 0; i < list.length; i++) {
            const r = String(list[i]);
            if (p === r || p.indexOf(r + ".") === 0 || r.indexOf(p + ".") === 0)
                return true;
        }
        return false;
    }

    function keepQueue(queue, items) {
        const next = [];
        const q = queue || [];
        for (let i = 0; i < q.length; i++) {
            if (!root.covers(items, q[i].path))
                next.push(q[i]);
        }
        return next;
    }

    // Only the page being restored. Clearing every preview made a launcher
    // reset snap the bar, dock and design back to the file as well.
    function dropPreviews(items: var) {
        const list = items || [];
        if (!list.length)
            return;
        if (root.covers(list, "design.surfaceTint"))
            Tokens.liveSurfaceTint = -1;
        if (root.covers(list, "typography.scale"))
            Typography.liveScale = -1;
        if (root.covers(list, "bar.height"))
            BarLayout.liveHeight = -1;
        if (root.covers(list, "bar.edgeGap"))
            BarLayout.liveEdge = -1;
        if (root.covers(list, "bar.endGap"))
            BarLayout.liveEnd = -1;
        if (root.covers(list, "bar.position"))
            BarLayout.livePosition = "";
        if (root.covers(list, "bar.autoHide"))
            BarLayout.liveAutoHide = -1;
        if (root.covers(list, "dock.iconSize"))
            DockLayout.liveIconSize = -1;
        if (root.covers(list, "dock.pad"))
            DockLayout.livePad = -1;
        if (root.covers(list, "dock.gap"))
            DockLayout.liveGap = -1;
        if (root.covers(list, "dock.enabled"))
            DockLayout.liveEnabled = -1;
        if (root.covers(list, "dock.autoHide"))
            DockLayout.liveAutoHide = -1;
        if (root.covers(list, "dock.showNames"))
            DockLayout.liveShowNames = -1;
        if (root.covers(list, "dock.theme"))
            DockLayout.liveTheme = "";
        if (root.covers(list, "dock.hover"))
            DockLayout.liveHover = "";
    }
}
