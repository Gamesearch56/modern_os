// Settings → Smartphone: phones through KDE Connect, via
// scripts/phone.sh. Devices are read while the page is open; pairing,
// features and the PC commands a phone may run go through here. The on/off
// switch is kdeconnect.enabled, the same one Privacy shows, so both pages
// always agree (KdeConnect starts and stops the daemon).
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    readonly property bool enabled: Config.kdeconnect.enabled
    property var devices: []
    property var commands: []
    property bool missing: false
    property bool loaded: false
    property bool searching: false
    readonly property bool installing: install.running
    property int _watchers: 0
    // The bar widget: a slow read in the background, a fast one while
    // its menu is open (watch / unwatch).
    property int _barWatchers: 0

    readonly property var paired: root.devices.filter(d => d.paired)
    readonly property var nearby: root.devices.filter(d => !d.paired && d.reachable)
    // The first paired phone in reach, or null.
    readonly property var connected: root.paired.find(d => d.reachable) || null

    function watchBar() {
        root._barWatchers++;
        root.refresh();
    }

    function unwatchBar() {
        root._barWatchers = Math.max(0, root._barWatchers - 1);
    }

    function watch() {
        root._watchers++;
        root.refresh();
        root.loadCommands();
    }

    function unwatch() {
        root._watchers = Math.max(0, root._watchers - 1);
    }

    function refresh() {
        if (!root.enabled || list.running)
            return;
        list.running = true;
    }

    // Asks the network again; phones answer within a few seconds.
    function search() {
        root.searching = true;
        root._run(["refresh"]);
        searchDone.restart();
    }

    function pair(id: string) { root._run(["pair", id]); }
    function unpair(id: string) { root._run(["unpair", id]); }
    function ring(id: string) { root._run(["ring", id]); }
    // Mounts the phone, then shows it in the desktop's own file manager.
    function browse(id: string) {
        if (browser.running)
            return;
        browser.device = id;
        browser.command = [Paths.script("phone.sh"), "browse", id];
        browser.running = true;
    }

    // The phone said it can do this when it connected (supportedPlugins:
    // its app's capabilities; an iPhone has no file browsing, for one).
    // Unknown until then: offer it, as before.
    function supports(device: var, plugin: string): bool {
        const list = device && device.supported;
        return !Array.isArray(list) || list.length === 0 || list.indexOf(plugin) >= 0;
    }

    function setPlugin(id: string, plugin: string, on: bool) {
        // Show the change at once; the next read confirms it.
        const next = root.devices.map(d => {
            if (d.id !== id || !d.plugins)
                return d;
            const p = Object.assign({}, d.plugins);
            p[plugin] = on;
            return Object.assign({}, d, { plugins: p });
        });
        root.devices = next;
        root._run(["plugin", id, plugin, on ? "on" : "off"]);
    }

    function loadCommands() {
        if (!root.enabled || cmdRead.running)
            return;
        cmdRead.command = [Paths.script("phone.sh"), "commands"];
        cmdRead.running = true;
    }

    // items: [{ id?, name, command }]; empty names or commands are dropped.
    function saveCommands(items: var) {
        root.commands = items;
        cmdRead.command = [Paths.script("phone.sh"), "set-commands", JSON.stringify(items)];
        cmdRead.running = true;
    }

    function installKdeConnect() {
        if (!install.running)
            install.running = true;
    }

    function _run(args: var) {
        Quickshell.execDetached([Paths.script("phone.sh")].concat(args));
        after.restart();
    }

    function _parseList(text: string, code: int) {
        root.loaded = true;
        if (code === 3) {
            root.missing = true;
            root.devices = [];
            return;
        }
        root.missing = false;
        try {
            const d = JSON.parse(String(text || "[]"));
            root.devices = Array.isArray(d) ? d : [];
        } catch (e) {
            Logger.warn("PhoneConnect", String(e));
        }
    }

    onEnabledChanged: {
        if (!root.enabled) {
            root.devices = [];
            return;
        }
        // The daemon needs a moment after KdeConnect starts it.
        after.restart();
    }

    Process {
        id: list
        command: [Paths.script("phone.sh"), "list"]
        stdout: StdioCollector {
            id: listOut
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const t = this.text.trim();
                if (t.length)
                    Logger.warn("PhoneConnect", t);
            }
        }
        onExited: code => root._parseList(listOut.text, code)
    }

    Process {
        id: cmdRead
        stdout: StdioCollector {
            id: cmdOut
        }
        onExited: code => {
            if (code !== 0)
                return;
            try {
                const c = JSON.parse(String(cmdOut.text || "[]"));
                if (Array.isArray(c))
                    root.commands = c;
            } catch (e) {
                Logger.warn("PhoneConnect", String(e));
            }
        }
    }

    Process {
        id: browser
        property string device: ""
        stdout: StdioCollector {
            id: browseOut
        }
        onExited: code => {
            let r = {};
            try {
                r = JSON.parse(String(browseOut.text || "{}").trim() || "{}");
            } catch (e) {
                r = {};
            }
            if (r.path) {
                Files.show(String(r.path), true);
                return;
            }
            const title = I18n.t("phone.browseTitle");
            if (r.missing) {
                if (Passwd.canManage) {
                    Notifications.toast(title, I18n.t("phone.browseInstalling"), "");
                    install.command = [Paths.script("pkg-mutate.sh"), "install"].concat(r.missing);
                    install.running = true;
                } else {
                    Notifications.toast(title, I18n.t("phone.browseAskAdmin"), "");
                }
                return;
            }
            if (r.locked) {
                const phone = root.devices.find(d => d.id === browser.device);
                Notifications.toast(I18n.t("phone.browseLockedTitle"), I18n.t("phone.browseLocked", { name: phone ? phone.name : "" }), "");
                return;
            }
            Notifications.toast(title, String(r.error || "").length
                ? I18n.t("phone.browseFailedWhy", { why: r.error })
                : I18n.t("phone.browseFailed"), "");
        }
    }

    Process {
        id: install
        command: [Paths.script("pkg-mutate.sh"), "install", "kdeconnect"]
        onExited: () => {
            KdeConnect.apply();
            after.restart();
        }
    }

    // Read again shortly after an action, and every few seconds while open.
    Timer {
        id: after
        interval: Motion.durationLong + Motion.durationExtraLong
        onTriggered: root.refresh()
    }
    Timer {
        id: searchDone
        interval: Motion.wifiScanMs
        onTriggered: {
            root.searching = false;
            root.refresh();
        }
    }
    Timer {
        interval: Motion.wifiScanMs
        running: root._watchers > 0 && root.enabled
        repeat: true
        onTriggered: root.refresh()
    }
    Timer {
        interval: Motion.durationProcessWatch * 3
        running: root._barWatchers > 0 && root._watchers === 0 && root.enabled
        repeat: true
        onTriggered: root.refresh()
    }
}
