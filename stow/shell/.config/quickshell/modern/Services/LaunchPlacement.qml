pragma Singleton

import Quickshell
import Quickshell.Hyprland
import QtQuick
import "../Commons"

// Opens a starting program's windows straight on the workspace it was
// started on. While it opens, a named Hyprland window rule sends windows
// whose class is one of its exact names (Steam: "steam") to that
// workspace, silently, at map time, so nothing flashes on the workspace
// the user moved on to. AppLaunch's move after open stays the fallback
// for programs whose class is not known ahead (Wine games).
// The rule is switched off Motion.launchHomeMs after the program's first
// window, or as soon as a start ends without one. Lua configs only;
// a config reload drops these rules on its own.
// Owns: hyprctl eval of rules named modern-launch-<id>.
Singleton {
    id: root

    // rule name -> time to switch it off (0: when the start ends)
    property var _rules: ({})

    function _name(id: string): string {
        return "modern-launch-" + String(id).toLowerCase().replace(/[^a-z0-9]+/g, "-");
    }

    function _eval(lua: string) {
        Quickshell.execDetached(["hyprctl", "eval", lua]);
    }

    // `classes`: lower-case names the program's window class may have.
    function place(id: string, classes: var, workspace: string) {
        if (Hyprland.usingLua !== true || !/^\d+$/.test(workspace))
            return;
        const names = (classes || []).map(c => String(c)).filter(c => /^[a-z0-9._+-]{2,}$/.test(c));
        if (!names.length)
            return;
        const pattern = "(?i)^(" + names.map(c => c.replace(/[.+]/g, "\\$&")).join("|") + ")$";
        const name = root._name(id);
        root._eval("hl.window_rule({ name = \"" + name + "\", enabled = true, match = { class = [[" + pattern
            + "]] }, workspace = \"" + workspace + " silent\" })");
        const next = Object.assign({}, root._rules);
        next[name] = 0;
        root._rules = next;
    }

    // The start ended; with a window, later windows still follow for a while.
    function settle(id: string, opened: bool) {
        const name = root._name(id);
        if (root._rules[name] === undefined)
            return;
        if (!opened) {
            root._off(name);
            return;
        }
        const next = Object.assign({}, root._rules);
        next[name] = Date.now() + Motion.launchHomeMs;
        root._rules = next;
        sweep.start();
    }

    function _off(name: string) {
        root._eval("hl.window_rule({ name = \"" + name + "\", enabled = false })");
        const next = Object.assign({}, root._rules);
        delete next[name];
        root._rules = next;
    }

    Timer {
        id: sweep
        interval: Motion.launchFocusMs / 2
        repeat: true
        onTriggered: {
            const now = Date.now();
            let left = 0;
            for (const name of Object.keys(root._rules)) {
                const until = root._rules[name];
                if (until > 0 && until <= now)
                    root._off(name);
                else if (until > 0)
                    left++;
            }
            if (!left)
                stop();
        }
    }
}
