.pragma library

// The first-run tour, in order: the screen you see, then finding and
// switching, then files and capture, then making it yours, then apps and
// keeping it current, connecting, and the shortcuts to remember it all.
// About 17 seconds a step keeps it under five minutes.
//   id       translation keys tour.<id>.title / .body
//   icon     shown on the card
//   keys     keybinds.* combos shown as keys (their live values)
//   extra    fixed keys that are not configurable
//   mark     what the card outlines on screen: "bar" | "dock" | ""
//   laptop   only where a touchpad is found
//   place    where the card sits: next to the "bar", the "controlCenter"
//            panel or the capture "toolbar"; "left" when the middle is
//            taken (the launcher); otherwise above the dock
var steps = [
    { id: "welcome", icon: "start-here", keys: [], mark: "" },
    { id: "bar", icon: "cs-panel", keys: [], mark: "bar", place: "bar" },
    { id: "controlCenter", icon: "preferences-system", keys: ["controlCenter"], mark: "", place: "controlCenter" },
    { id: "launcher", icon: "view-app-grid-symbolic", keys: ["launcher"], mark: "", place: "left" },
    { id: "dock", icon: "view-bottom-pane-symbolic", keys: [], mark: "dock" },
    { id: "overview", icon: "view-pages-overview", keys: ["overview", "switcher"], mark: "" },
    { id: "trackpad", icon: "input-touchpad", keys: [], mark: "", laptop: true },
    { id: "files", icon: "system-file-manager", keys: ["fileManager"], mark: "" },
    { id: "screenshots", icon: "camera-photo", keys: ["screenshotRegion", "colorPicker"], mark: "", place: "toolbar" },
    { id: "clipboard", icon: "edit-paste", keys: ["clipboard"], mark: "" },
    { id: "wallpaper", icon: "preferences-desktop-wallpaper", keys: ["wallpaperPicker"], mark: "" },
    { id: "customize", icon: "preferences-desktop-theme", keys: ["settings"], mark: "" },
    { id: "store", icon: "system-software-install", keys: [], mark: "" },
    { id: "updates", icon: "system-software-update", keys: [], mark: "" },
    { id: "phoneAi", icon: "smartphone", keys: ["aiChat"], mark: "" },
    { id: "shortcuts", icon: "preferences-desktop-keyboard", keys: ["cheatsheet"], mark: "" },
    { id: "manual", icon: "help-contents", keys: ["manual"], mark: "" }
];

// The steps for this computer: without a touchpad the trackpad one goes.
function forDevice(touchpad) {
    return steps.filter(function (s) { return touchpad || !s.laptop; });
}

// "<1 min" style estimate, in whole minutes, at secondsPerStep each.
function minutes(count, secondsPerStep) {
    return Math.max(1, Math.round(count * secondsPerStep / 60));
}
