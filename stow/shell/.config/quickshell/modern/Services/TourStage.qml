// What each tour step opens and closes again (Services/Tour). The
// Overview step first opens a few sample windows, so there is something
// to see, and closes them when the step is over.
import Quickshell
import QtQuick
import "../Commons"

QtObject {
    id: root

    // The layer namespace the step's panel maps with: the card waits for
    // it, so it maps after the panel and stays on top. "" opens a window.
    function layerFor(id: string): string {
        switch (id) {
        case "screenshots":
            return "modern-screenshot";
        case "clipboard":
            return "modern-clipboard";
        case "controlCenter":
        case "launcher":
        case "overview":
            return "quickshell";
        }
        return "";
    }

    function enter(id: string) {
        switch (id) {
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
            root._openSamples();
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
        case "settings":
            Settings.openAt("applications", "");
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
    }

    function leave(id: string) {
        switch (id) {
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
            samplesWait.stop();
            Overview.dismiss();
            root._closePending = true;
            if (!Overview.open)
                samplesClose.restart();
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
        case "settings":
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

    // A fresh desktop has no windows, and an empty Overview shows nothing.
    readonly property string sampleClass: "modern-tour-sample"

    function _openSamples() {
        root._closePending = false;
        samplesClose.stop();
        Files.show("", false);
        for (let i = 0; i < 2; i++)
            Quickshell.execDetached(["kitty", "--class", root.sampleClass,
                "-o", "confirm_os_window_close=0", "-o", "remember_window_size=no"]);
        samplesWait.restart();
    }

    function _closeSamples() {
        // The next step shows Files itself.
        if (!(Tour.active && Tour.step.id === "files"))
            Files.hide();
        const list = Hypr.toplevelList || [];
        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            const ipc = t && t.lastIpcObject || ({});
            const cls = String((t && t.wayland ? t.wayland.appId : "") || ipc.class || "");
            if (cls === root.sampleClass)
                Hypr.closeWindow(String(t.address || ""));
        }
        // One that maps late (or was missed above) closes all the same.
        Quickshell.execDetached(["pkill", "-f", "--", "--class " + root.sampleClass]);
    }

    // Closing a window the Overview is still capturing ends the shell's
    // Wayland connection (invalid object): close them once it is gone.
    property bool _closePending: false

    property Connections overviewGone: Connections {
        target: Overview
        function onOpenChanged() {
            if (!Overview.open && root._closePending)
                samplesClose.restart();
        }
    }

    property Timer samplesClose: Timer {
        interval: Motion.mediumMs
        onTriggered: {
            if (Overview.open)
                return;
            root._closePending = false;
            root._closeSamples();
        }
    }

    // The windows map first, then the Overview opens on them.
    property Timer samplesWait: Timer {
        interval: Motion.tourSamplesMs
        onTriggered: {
            if (Tour.active && Tour.step.id === "overview")
                Overview.present();
        }
    }
}
