.pragma library

// The first-run tour, in order: the screen you see, then finding and
// switching, then files and capture, then making it yours, apps, the
// settings for everyday work, connecting, and where to look things up.
//   id       translation keys tour.<id>.title / .body
//   icon     shown on the card
//   keys     keybinds.* combos shown as keys (their live values)
//   mark     what the backdrop leaves clear and outlines: "bar" | "dock"
//            | "window" (the window the step opened); "" dims everything
//            except panels the step opened (they sit above the backdrop)
//   laptop   only where a touchpad is found
//   place    where the card sits when nothing is marked: next to the
//            "controlCenter" panel or the capture "toolbar", "left" when
//            the middle is taken (the launcher); otherwise above the dock
//   parts    what Next shows inside the step before the next step: each
//            part has its own text tour.<id>.<part> and opens its own page,
//            menu or mode (TourParts); the step title stays
var steps = [
    // caps: keys shown as they are; \uF17A is the Windows logo of the Nerd Font
    // (Inter and JetBrains Mono have no ⊞ sign); \u2318 is the Mac Command key.
    { id: "welcome", icon: "start-here", keys: [], caps: ["\uF17A SUPER", "\u2318 SUPER"], mark: "" },
    { id: "bar", icon: "cs-panel", keys: [], mark: "bar", place: "bar",
        parts: ["left", "clock", "right"] },
    { id: "controlCenter", icon: "preferences-system", keys: ["controlCenter"], mark: "", place: "controlCenter",
        parts: ["tiles", "levels", "inbox"] },
    { id: "launcher", icon: "view-app-grid-symbolic", keys: ["launcher"], mark: "", place: "left",
        parts: ["search", "calc", "emoji", "files", "web", "apps"] },
    { id: "dock", icon: "view-bottom-pane-symbolic", keys: [], mark: "dock" },
    { id: "overview", icon: "view-pages-overview", keys: ["overview", "switcher"], mark: "" },
    { id: "trackpad", icon: "input-touchpad", keys: [], mark: "", laptop: true },
    { id: "files", icon: "system-file-manager", keys: ["fileManager"], mark: "window",
        parts: ["places", "new", "sort", "details", "view"] },
    { id: "screenshots", icon: "camera-photo", keys: ["screenshotRegion", "colorPicker"], mark: "", place: "toolbar",
        parts: ["capture", "record", "text", "qr"] },
    { id: "clipboard", icon: "edit-paste", keys: ["clipboard"], mark: "" },
    { id: "wallpaper", icon: "preferences-desktop-wallpaper", keys: ["wallpaperPicker"], mark: "window" },
    { id: "customize", icon: "preferences-desktop-theme", keys: ["settings"], mark: "window",
        parts: ["design", "bar", "dock", "launcher"] },
    { id: "store", icon: "system-software-install", keys: [], mark: "window",
        parts: ["discover", "category", "search", "installed"] },
    { id: "settings", icon: "preferences-system", keys: ["settings"], mark: "window",
        parts: ["apps", "network", "bluetooth", "printers", "keyboard", "privacy", "backup", "update"] },
    { id: "phoneAi", icon: "smartphone", keys: ["aiChat"], mark: "window",
        parts: ["phone", "ai"] },
    { id: "shortcuts", icon: "preferences-desktop-keyboard", keys: ["cheatsheet"], mark: "window" },
    { id: "manual", icon: "help-contents", keys: ["manual"], mark: "window" }
];

// The steps for this computer: without a touchpad the trackpad one goes.
function forDevice(touchpad) {
    return steps.filter(function (s) { return touchpad || !s.laptop; });
}

// Pages shown in all: a step without parts is one page.
function pages(list) {
    return list.reduce(function (n, s) { return n + Math.max(1, (s.parts || []).length); }, 0);
}

// "<1 min" style estimate, in whole minutes, at secondsPerPage each.
function minutes(count, secondsPerPage) {
    return Math.max(1, Math.round(count * secondsPerPage / 60));
}
