// First-run tour: a card walks through the desktop step by step and opens
// the real thing each step talks about (control panel, launcher, Overview,
// Files, Settings pages, App Store, …). It starts once by itself, after
// the first-run wizard; the Manual's "Start tour" button (or
// `qs -c modern ipc call tour start`) shows it again.
// Seen: $XDG_STATE_HOME/modern/tour-done.
pragma Singleton

import Quickshell
import Quickshell.Hyprland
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
    readonly property int minutes: Steps.minutes(Steps.pages(root.steps), 8)
    // Inside a step: Next first walks its parts (TourParts), each with its
    // own text and the page, menu or mode it opens.
    property int part: 0
    readonly property var parts: root.step.parts || []
    readonly property string partId: String(root.parts[root.part] || "")
    // A part names only what this computer has: the bar's battery, the
    // control centre's power mode tile (a laptop, power-profiles-daemon).
    readonly property string _without: {
        if (root.partId === "right" && !Battery.hasBattery)
            return "NoBattery";
        if (root.partId === "tiles" && !PowerProfile.available)
            return "NoPower";
        if (root.partId === "levels" && !root._canBright)
            return "NoBrightness";
        return "";
    }
    // The control centre opens on the focused monitor; its brightness
    // slider shows only where that screen can be dimmed (Sliders.qml).
    readonly property bool _canBright: {
        void Brightness.displays;
        void Brightness.listReady;
        void Hypr.focusedMonitorName();
        const scr = (Quickshell.screens || []).find(sc => sc.name === Hypr.focusedMonitorName());
        const desc = scr ? Hypr.monitorDescription(scr) : "";
        return desc.length > 0 && Brightness.canAdjust(desc);
    }
    readonly property string bodyKey: root.partId.length
        ? "tour." + root.step.id + "." + root.partId + root._without
        : "tour." + root.step.id + ".body"
    // What the backdrop leaves clear: "bar" | "dock" | "window" | "".
    readonly property string mark: String(root.step.mark || "")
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
        root.part = 0;
        root.active = true;
        root._enter();
    }

    function next() {
        if (root.part < root.parts.length - 1) {
            root._partTo(root.part + 1);
            return;
        }
        if (root.index >= root.count - 1) {
            root.end();
            return;
        }
        root._leave();
        // Part first: with the old part on the new step (part 4 of Files
        // on Screenshots' four parts) the card asked for a missing key.
        root.part = 0;
        root.index++;
        root._enter();
    }

    function back() {
        if (root.part > 0) {
            root._partTo(root.part - 1);
            return;
        }
        if (root.index <= 0)
            return;
        root._leave();
        root.part = 0;
        root.index--;
        root.part = Math.max(0, root.parts.length - 1);
        root._enter();
    }

    function _partTo(n: int) {
        runner.leave(String(root.step.id), root.partId);
        root.part = n;
        runner.enter(String(root.step.id), root.partId);
        if (root.mark === "window")
            spot.settle();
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
        spot.clear();
        spot.screen = root.screen;
        const quiet = ["welcome", "bar", "trackpad"];
        // Steps that open something map the card again after it, on top.
        if (quiet.indexOf(root.step.id) >= 0) {
            root.cardShown = true;
            return;
        }
        root.cardShown = false;
        // A panel can take a moment to map (the first launcher in a slow
        // VM): wait for it, so the card does not show and get covered.
        root._awaitLayer = stage.layerFor(String(root.step.id));
        remap.interval = root._awaitLayer.length ? Motion.processWatchMs / 4 : Motion.durationLong;
        stage.enter(String(root.step.id));
        if (root.partId.length)
            runner.enter(String(root.step.id), root.partId);
        remap.restart();
    }

    function _leave() {
        root._awaitLayer = "";
        if (root.partId.length)
            runner.leave(String(root.step.id), root.partId);
        stage.leave(String(root.step.id));
        spot.clear();
    }

    property string _awaitLayer: ""

    readonly property TourStage stage: TourStage {}
    readonly property TourParts runner: TourParts {}
    readonly property TourSpot spot: TourSpot {}

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!root.active || root.cardShown || !root._awaitLayer.length || !event || event.name !== "openlayer")
                return;
            if (String(event.data || "") !== root._awaitLayer)
                return;
            root._awaitLayer = "";
            remap.interval = Motion.shortMs;
            remap.restart();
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

    // Once the bar and dock are on screen to point at; not the update
    // check's 12 s settle, which kept a first boot waiting.
    Timer {
        id: autoStart
        interval: Motion.tourStartMs
        onTriggered: {
            if (!root._seen && !FirstRun.isFirstRun)
                root.start();
        }
    }

    Timer {
        id: remap
        interval: Motion.durationLong
        onTriggered: {
            root.cardShown = root.active;
            if (root.active && root.mark === "window")
                spot.settle();
        }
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
