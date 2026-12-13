// Path classifiers for ConfigWrite. Kept out of the singleton so
// ConfigWrite.qml stays under the lint-layers line cap.
import QtQuick
import "../Commons"

QtObject {
    id: self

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

    function applyWriteFlags(target: var, path: string) {
        target._patchChrome = self.chromePath(path);
        target._applyMime = self.mimePath(path);
        // Runtime hl.config stores sensitivity but does not move the pointer.
        target._reloadHypr = path === "monitors" || path.indexOf("monitors.") === 0
            || path === "windowRules"
            || path === "windows.layout" || path === "windows.snap"
            || path === "windows.workspaceLayouts" || path.indexOf("windows.workspaceLayouts.") === 0
            || path === "motion.scale" || path === "motion"
            || path === "gaming" || path.indexOf("gaming.") === 0
            || path === "input.mouseSideButtons" || path === "input.mouseSensitivity";
        target._patchMonitors = path === "monitors" || path.indexOf("monitors.") === 0;
        target._patchKeyboard = path === "input" || path === "input.kbLayout"
            || path === "input.kbVariant";
        target._patchSessionChrome = path === "language" || path.indexOf("language.") === 0;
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
            if (self.hyprPath(p))
                target._restoreReloadHypr = true;
            if (p === "monitors" || p.indexOf("monitors.") === 0)
                target._restoreMonitors = true;
            if (p === "input.kbLayout" || p === "input.kbVariant")
                target._restoreKeyboard = true;
            if (p.indexOf("language.") === 0)
                target._restoreSessionChrome = true;
            if (self.chromePath(p) || p === "design" || p === "typography")
                target._restoreChrome = true;
            if (self.cursorPath(p))
                target._restoreCursor = true;
            if (self.mimePath(p))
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
            if (!self.covers(items, q[i].path))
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
        if (self.covers(list, "design.surfaceTint"))
            Tokens.liveSurfaceTint = -1;
        if (self.covers(list, "typography.scale"))
            Typography.liveScale = -1;
        if (self.covers(list, "bar.height"))
            BarLayout.liveHeight = -1;
        if (self.covers(list, "bar.padding"))
            BarLayout.livePadding = -1;
        if (self.covers(list, "bar.edgeGap"))
            BarLayout.liveEdge = -1;
        if (self.covers(list, "bar.endGap"))
            BarLayout.liveEnd = -1;
        if (self.covers(list, "bar.position"))
            BarLayout.livePosition = "";
        if (self.covers(list, "bar.autoHide"))
            BarLayout.liveAutoHide = -1;
        if (self.covers(list, "dock.iconSize"))
            DockLayout.liveIconSize = -1;
        if (self.covers(list, "dock.pad"))
            DockLayout.livePad = -1;
        if (self.covers(list, "dock.gap"))
            DockLayout.liveGap = -1;
        if (self.covers(list, "dock.enabled"))
            DockLayout.liveEnabled = -1;
        if (self.covers(list, "dock.autoHide"))
            DockLayout.liveAutoHide = -1;
        if (self.covers(list, "dock.showNames"))
            DockLayout.liveShowNames = -1;
        if (self.covers(list, "dock.theme"))
            DockLayout.liveTheme = "";
        if (self.covers(list, "dock.hover"))
            DockLayout.liveHover = "";
        if (self.covers(list, "dock.background"))
            DockLayout.liveBackground = -1;
        if (self.covers(list, "dock.allApps"))
            DockLayout.liveAllApps = -1;
    }

    // Slider drags only call set() on release. Closing Settings (or a
    // reboot) while a live preview is still held used to drop the value.
    function commitLive(writer) {
        if (!writer || typeof writer.set !== "function")
            return;
        if (Tokens.liveSurfaceTint >= 0)
            writer.set("design.surfaceTint", Tokens.liveSurfaceTint);
        if (Typography.liveScale >= 0)
            writer.set("typography.scale", Typography.liveScale);
        if (BarLayout.liveHeight >= 0)
            writer.set("bar.height", Math.round(BarLayout.liveHeight));
        if (BarLayout.livePadding >= 0)
            writer.set("bar.padding", Math.round(BarLayout.livePadding));
        if (BarLayout.liveEdge >= 0)
            writer.set("bar.edgeGap", Math.round(BarLayout.liveEdge));
        if (BarLayout.liveEnd >= 0)
            writer.set("bar.endGap", Math.round(BarLayout.liveEnd));
        if (BarLayout.livePosition.length > 0)
            writer.set("bar.position", BarLayout.livePosition);
        if (BarLayout.liveAutoHide >= 0)
            writer.set("bar.autoHide", BarLayout.liveAutoHide === 1);
        if (DockLayout.liveIconSize >= 0)
            writer.set("dock.iconSize", Math.round(DockLayout.liveIconSize));
        if (DockLayout.livePad >= 0)
            writer.set("dock.pad", Math.round(DockLayout.livePad));
        if (DockLayout.liveGap >= 0)
            writer.set("dock.gap", Math.round(DockLayout.liveGap));
        if (DockLayout.liveEnabled >= 0)
            writer.set("dock.enabled", DockLayout.liveEnabled === 1);
        if (DockLayout.liveAutoHide >= 0)
            writer.set("dock.autoHide", DockLayout.liveAutoHide === 1);
        if (DockLayout.liveShowNames >= 0)
            writer.set("dock.showNames", DockLayout.liveShowNames === 1);
        if (DockLayout.liveTheme.length > 0)
            writer.set("dock.theme", DockLayout.liveTheme);
        if (DockLayout.liveHover.length > 0)
            writer.set("dock.hover", DockLayout.liveHover);
        if (DockLayout.liveBackground >= 0)
            writer.set("dock.background", DockLayout.liveBackground === 1);
        if (DockLayout.liveAllApps >= 0)
            writer.set("dock.allApps", DockLayout.liveAllApps === 1);
    }
}
