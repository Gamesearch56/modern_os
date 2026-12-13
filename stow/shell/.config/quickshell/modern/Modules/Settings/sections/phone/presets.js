.pragma library

// Ready-made commands for the phone: translation key (phone.preset.*)
// and what runs here. Always offered, also after one was removed.
var list = [
    { key: "volumeUp", group: "sound", command: "modern volume up" },
    { key: "volumeDown", group: "sound", command: "modern volume down" },
    { key: "mute", group: "sound", command: "modern volume mute" },
    { key: "playPause", group: "media", command: "modern media play-pause" },
    { key: "next", group: "media", command: "modern media next" },
    { key: "previous", group: "media", command: "modern media previous" },
    { key: "screenshot", group: "screen", command: "modern screenshot full" },
    { key: "nightLight", group: "screen", command: "qs -c modern ipc call nightlight toggle" },
    { key: "screenOff", group: "screen", command: "hyprctl dispatch 'hl.dsp.dpms({ action = \"off\" })'" },
    { key: "lock", group: "power", command: "qs -c modern ipc call session lock" },
    { key: "suspend", group: "power", command: "modern power suspend" },
    { key: "reboot", group: "power", command: "systemctl reboot" },
    { key: "poweroff", group: "power", command: "systemctl poweroff" }
];

var groups = ["sound", "media", "screen", "power"];

function inGroup(g) {
    return list.filter(function (p) { return p.group === g; });
}
