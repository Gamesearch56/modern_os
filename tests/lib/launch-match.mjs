// Runs the window-matching functions of HyprAutostart.qml and
// AppLaunch.qml outside QML: which window ends a start, which window is
// a program's (dock dot, raise). Prints one line per failed case.
import { readFileSync } from "node:fs";

const [autostartQml, appLaunchQml] = process.argv.slice(2);

// function NAME(args): type { ... } → plain JS, type annotations dropped.
function extract(src, name) {
    const at = src.indexOf("function " + name + "(");
    if (at < 0)
        throw new Error("no function " + name);
    let i = src.indexOf("{", src.indexOf(")", at));
    let depth = 0, end = i;
    for (; end < src.length; end++) {
        if (src[end] === "{") depth++;
        else if (src[end] === "}" && --depth === 0) break;
    }
    const head = src.slice(at, i).replace(/\)\s*:\s*\w+\s*$/, ")").replace(/(\w+)\s*:\s*\w+/g, "$1");
    return head + src.slice(i, end + 1);
}

const as = readFileSync(autostartQml, "utf8");
const root = {};
const asFns = ["_norm", "_urlTokens", "_fieldMatches"];
for (const f of asFns)
    root[f] = new Function("root", "return " + extract(as, f))(root);

const al = readFileSync(appLaunchQml, "utf8");
const entries = {};
const DesktopEntries = { byId: id => entries[id] || null };
const hints = new Function("root", "DesktopEntries", "return " + extract(al, "_hints"))(root, DesktopEntries);

let failed = 0;
function expect(what, got, want) {
    if (got !== want) {
        console.log("FAIL " + what + ": got " + got + ", want " + want);
        failed++;
    }
}

const drive = "vivaldi-drive.proton.me__-Default";
expect("proton-drive matches its web app window", root._fieldMatches(drive, "proton-drive"), true);
expect("proton-mail still matches", root._fieldMatches("vivaldi-mail.proton.me__-Default", "proton-mail"), true);
expect("proton-calendar still matches", root._fieldMatches("vivaldi-calendar.proton.me__-Default", "proton-calendar"), true);
expect("proton-drive is not the mail window", root._fieldMatches("vivaldi-mail.proton.me__-Default", "proton-drive"), false);
expect("proton-drive is not plain Vivaldi", root._fieldMatches("vivaldi-stable", "proton-drive"), false);

entries["proton-drive"] = { startupClass: "proton-drive", command: ["modern", "vivaldi", "--app=https://drive.proton.me"] };
const h = hints("proton-drive", null);
expect("web app hint is its host", h.includes("drive.proton.me"), true);
expect("no wrapper or browser hint", h.includes("modern") || h.includes("vivaldi"), false);
entries["firefox"] = { command: ["/usr/lib/firefox/firefox", "%u"] };
expect("a program keeps its file name hint", hints("firefox", null).includes("firefox"), true);

// Tray-only programs: a new tray icon ends the start, an old one does not.
const Tray = { items: [] };
const tray = new Function("root", "Tray", "return " + extract(al, "_tray"))(root, Tray);
const indicator = ["org.kde.kdeconnect.nonplasma", "nonplasma", "kdeconnect-indicator"];
expect("no tray icon yet", tray(indicator, []), "");
Tray.items = [{ id: "kdeconnect-indicator", title: "KDE Connect" }];
expect("the indicator's icon ends its start", tray(indicator, []) !== "", true);
expect("an icon that was there before does not", tray(indicator, ["kdeconnectindicator", "kdeconnect"]), "");
Tray.items = [{ id: "spotify", title: "Spotify" }];
expect("another program's icon does not", tray(indicator, []), "");

process.exit(failed ? 1 : 0);
