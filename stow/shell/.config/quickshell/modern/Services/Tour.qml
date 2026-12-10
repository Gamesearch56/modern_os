// First-run tour: a card walks through the desktop step by step and opens
// the real thing each step talks about (control panel, launcher, Overview,
// Files, Settings pages, App Store, …). It starts once by itself, after
// the first-run wizard; the Manual's "Start tour" button (or
// `qs -c modern ipc call tour start`) shows it again.
// Seen: $XDG_STATE_HOME/modern/tour-done.
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"
import "tourSteps.js" as Steps

Singleton {
    id: root

    property bool active: false
    property int index: 0
    property var steps: Steps.forDevice(false)
    property var screen: null
    // Off while a step opens its part of the desktop, so the card maps
    // again afterwards and stays on top of it.
    property bool cardShown: false
    property bool _touchpad: false
    property bool _seen: true
    property bool _armed: false
    // Where the user was, to go back after the tour.
    property int _homeWorkspace: 0

    readonly property var step: root.steps[root.index] || ({})
    readonly property int count: root.steps.length
    readonly property int minutes: Steps.minutes(root.count, 17)
    // Steps whose panel holds the keyboard: the card leaves it there.
    readonly property bool panelStep: ["controlCenter", "launcher", "overview", "screenshots", "clipboard"].indexOf(String(root.step.id)) >= 0

    // Only the shell calls this; other apps use requestStart().
    function arm() {
        root._armed = true;
        root._maybeAutoStart();
    }

    function _maybeAutoStart() {
        if (root._armed && !root._seen && !FirstRun.isFirstRun && !root.active)
            autoStart.restart();
    }

    // From another program (the Manual): ask the shell over IPC.
    function requestStart() {
        Quickshell.execDetached(["qs", "-c", "modern", "ipc", "call", "tour", "start"]);
    }

    function start() {
        if (root.active)
            return;
        touch.running = true;
        root.screen = root._focusedScreen();
        root._blankDesktop();
        root.index = 0;
        root.active = true;
        root._enter();
    }

    function next() {
        if (root.index >= root.count - 1) {
            root.end();
            return;
        }
        root._leave();
        root.index++;
        root._enter();
    }

    function back() {
        if (root.index <= 0)
            return;
        root._leave();
        root.index--;
        root._enter();
    }

    function end() {
        if (!root.active)
            return;
        root._leave();
        root.active = false;
        root.cardShown = false;
        root._seen = true;
        seen.setText("done\n");
        // Back to where the tour started, unless something opened here.
        if (root._homeWorkspace > 0 && !Hypr._workspaceHasWindows(root._tourWorkspace))
            Hypr.focusWorkspace(root._homeWorkspace);
        root._homeWorkspace = 0;
    }

    property int _tourWorkspace: 0

    // The tour runs on an empty workspace, so open windows are out of the
    // way. Fixed mode stays in this screen's five; dynamic takes any free id.
    function _blankDesktop() {
        const ws = Hypr.focusedWorkspace;
        const cur = ws ? Number(ws.id) : 0;
        root._homeWorkspace = 0;
        root._tourWorkspace = 0;
        if (cur > 0 && !Hypr._workspaceHasWindows(cur))
            return;
        let id = 0;
        if ((Config.monitors?.workspaceMode || "dynamic") === "fixed") {
            const range = Hypr.reservedRange(root.screen);
            for (let n = range ? range.from : 0; range && n <= range.to; n++) {
                if (n !== cur && !Hypr._workspaceHasWindows(n)) {
                    id = n;
                    break;
                }
            }
        } else {
            id = Hypr.nextFreeWorkspaceId();
        }
        if (id <= 0)
            return;
        root._homeWorkspace = cur;
        root._tourWorkspace = id;
        Hypr.focusWorkspace(id);
    }

    function _enter() {
        const quiet = ["welcome", "bar", "trackpad"];
        // Steps that open something map the card again after it, on top.
        if (quiet.indexOf(root.step.id) >= 0) {
            root.cardShown = true;
            return;
        }
        root.cardShown = false;
        switch (root.step.id) {
        case "controlCenter":
            Notifications.show();
            break;
        case "launcher":
            Launcher.show();
            break;
        case "dock":
            Dock.tourReveal = true;
            break;
        case "overview":
            Overview.present();
            break;
        case "files":
            Files.show("", false);
            break;
        case "screenshots":
            Screenshot.pick("region");
            break;
        case "clipboard":
            Clipboard.show();
            break;
        case "wallpaper":
            Wallpaper.pick();
            break;
        case "customize":
            Settings.openAt("design", "");
            break;
        case "store":
            Store.show();
            break;
        case "updates":
            Settings.openAt("system", "");
            break;
        case "phoneAi":
            Settings.openAt("phone", "");
            break;
        case "shortcuts":
            Cheatsheet.show();
            break;
        case "manual":
            Quickshell.execDetached([Paths.script("modern-manual")]);
            break;
        }
        remap.restart();
    }

    function _leave() {
        switch (root.step.id) {
        case "controlCenter":
            Notifications.panelOpen = false;
            break;
        case "launcher":
            Launcher.hide();
            break;
        case "dock":
            Dock.tourReveal = false;
            break;
        case "overview":
            Overview.dismiss();
            break;
        case "files":
            Files.hide();
            break;
        case "screenshots":
            Screenshot.cancelHud();
            break;
        case "clipboard":
            Clipboard.hide();
            break;
        case "wallpaper":
            Wallpaper.hide();
            break;
        case "customize":
        case "updates":
        case "phoneAi":
            Settings.close();
            break;
        case "store":
            Store.hide();
            break;
        case "shortcuts":
            Cheatsheet.hide();
            break;
        }
    }

    function _focusedScreen(): var {
        const name = Hypr.focusedMonitorName();
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === name)
                return screens[i];
        }
        return screens.length ? screens[0] : null;
    }

    Connections {
        target: FirstRun
        function onIsFirstRunChanged() { root._maybeAutoStart(); }
    }

    // After login settles, so the bar and dock are there to point at.
    Timer {
        id: autoStart
        interval: Motion.durationBootSettle
        onTriggered: {
            if (!root._seen && !FirstRun.isFirstRun)
                root.start();
        }
    }

    Timer {
        id: remap
        interval: Motion.durationLong
        onTriggered: root.cardShown = root.active
    }

    FileView {
        id: seen
        path: Paths.stateHome + "/modern/tour-done"
        printErrors: false
        onLoaded: root._seen = true
        onLoadFailed: {
            root._seen = false;
            root._maybeAutoStart();
        }
    }

    // Laptops get the trackpad step.
    Process {
        id: touch
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                root._touchpad = /touchpad/i.test(this.text);
                const at = root.step.id;
                root.steps = Steps.forDevice(root._touchpad);
                const i = root.steps.findIndex(s => s.id === at);
                root.index = i >= 0 ? i : 0;
            }
        }
    }

    IpcHandler {
        target: "tour"
        function start(): void {
            root.start();
        }
        function end(): void {
            root.end();
        }
    }
}
