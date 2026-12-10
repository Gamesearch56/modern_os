// Screen tools next to screenshots: read text (OCR) or QR codes from a
// part of the screen, and pick a colour. Results go to the clipboard
// and a toast. Started from the screenshot toolbar or over IPC:
//   qs -c modern ipc call screenread text | qr | color
pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Singleton {
    id: root

    property string _kind: ""
    property var _install: []
    readonly property bool busy: read.running || picker.running

    // kind: "text" or "qr"; mode: "region" | "window" | "full".
    function run(kind: string, mode: string, geom: string, output: string) {
        if (read.running)
            return;
        root._kind = kind;
        read.command = [Paths.script("screen-read.sh"), kind, mode, geom || "", output || ""];
        read.running = true;
    }

    // After the screenshot toolbar has left the screen.
    function pickColor() {
        pickDelay.restart();
    }

    function _short(text: string): string {
        const t = String(text || "");
        return t.length > 280 ? t.slice(0, 280) + "…" : t;
    }

    function _done(text: string, code: int) {
        let r = null;
        try {
            r = JSON.parse(String(text || "").trim().split("\n").pop() || "null");
        } catch (e) {
            r = null;
        }
        const title = I18n.t(root._kind === "qr" ? "screenRead.qrTitle" : "screenRead.textTitle");
        if (r && r.missing) {
            root._install = r.missing;
            if (Passwd.canManage) {
                Notifications.toast(title, I18n.t("screenRead.installing", { packages: r.missing.join(", ") }), "");
                install.command = [Paths.script("pkg-mutate.sh"), "install"].concat(r.missing);
                install.running = true;
            } else {
                Notifications.toast(title, I18n.t("screenRead.askAdmin", { packages: r.missing.join(", ") }), "");
            }
            return;
        }
        if (!r || code !== 0) {
            Notifications.toast(title, I18n.t("screenRead.failed"), "");
            return;
        }
        if (!r.found) {
            Notifications.toast(title, I18n.t(root._kind === "qr" ? "screenRead.noQr" : "screenRead.noText"), "");
            return;
        }
        Notifications.toast(I18n.t("screenRead.copied", { what: title }), root._short(r.text), "");
    }

    Process {
        id: read
        stdout: StdioCollector {
            id: readOut
        }
        onExited: code => root._done(readOut.text, code)
    }

    Process {
        id: install
        onExited: code => Notifications.toast(I18n.t("screenRead.toolsTitle"),
            I18n.t(code === 0 ? "screenRead.installed" : "screenRead.installFailed"), "")
    }

    Timer {
        id: pickDelay
        interval: Motion.mediumMs
        onTriggered: picker.running = true
    }

    // hyprpicker -a copies the colour itself; it prints it too.
    Process {
        id: picker
        command: ["hyprpicker", "-a", "-f", "hex"]
        stdout: StdioCollector {
            id: pickOut
        }
        onExited: code => {
            const hex = pickOut.text.trim();
            if (code === 0 && /^#?[0-9a-fA-F]{6}$/.test(hex))
                Notifications.toast(I18n.t("screenRead.colorCopied"), hex.startsWith("#") ? hex : "#" + hex, "");
        }
    }

    IpcHandler {
        target: "screenread"
        function text(): void {
            Screenshot.pickTool("text");
        }
        function qr(): void {
            Screenshot.pickTool("qr");
        }
        function color(): void {
            root.pickColor();
        }
    }
}
