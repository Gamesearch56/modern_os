.pragma library

// Settings sections: icon, place in the sidebar, search words and what
// Restore resets. One list for the Settings app (Modules/Settings/
// Catalog.qml) and the launcher, which finds a page by the same words.
// Mirrors sections/*/section.json.

var ids = [
    "overview", "users", "privacy", "phone", "power",
    "design", "bar", "dock", "launcher",
    "applications", "screenshots", "gaming", "ai",
    "language", "keyboard",
    "displays", "audio", "network", "bluetooth", "printers",
    "storage", "backup", "firewall", "system"
];

var groupOrder = [
    "general", "appearance", "apps", "input", "devices", "system"
];

var byId = {
    overview: { icon: "view-pages-overview", order: 10, group: "general", keywords: ["about", "hardware", "software", "boot", "stats"] },
    users: { icon: "user-identity", order: 12, group: "general", keywords: ["accounts", "passwd", "autologin", "groups"] },
    privacy: { icon: "security-high", order: 14, group: "general", keywords: ["dnd", "kdeconnect", "quiet", "notifications", "clipboard", "zwischenablage", "history", "microphone", "mikrofon", "camera", "kamera", "screen share"], restore: ["general.dndSchedule", "general.notificationTimeoutMs", "kdeconnect", "census", "clipboard", "privacyIndicators"] },
    phone: { icon: "phone", order: 15, group: "general", keywords: ["kdeconnect", "phone", "smartphone", "handy", "telefon", "android", "iphone", "pair", "koppeln", "commands", "befehle", "clipboard", "notifications"], restore: ["kdeconnect"] },
    power: { icon: "battery", order: 16, group: "general", keywords: ["lid", "suspend", "energy", "idle", "battery", "charge", "remaining", "health"], restore: ["power", "general.idleTimings"] },
    design: { icon: "preferences-desktop-theme", order: 20, group: "appearance", keywords: ["theme", "motion", "wallpaper", "windows", "gaps", "cursor", "4k", "provider", "palette", "night light", "nachtlicht", "blue light", "blaulicht", "warm"], restore: ["design", "typography", "motion", "windows", "nightLight"] },
    bar: { icon: "cs-panel", order: 22, group: "appearance", keywords: ["widgets", "layout", "topbar", "clock", "calendar", "date", "height", "höhe", "size", "padding", "innenabstand"], restore: ["bar", "widgets"] },
    // The enable switch and the pinned apps stay out of this list,
    // so Restore cannot replace either.
    dock: { icon: "view-bottom-pane-symbolic", order: 23, group: "appearance", keywords: ["icons", "pins", "theme", "autohide", "applications"], restore: ["dock.autoHide", "dock.background", "dock.allApps", "dock.iconSize", "dock.showNames", "dock.pad", "dock.gap", "dock.theme", "dock.hover"] },
    launcher: { icon: "view-app-grid-symbolic", order: 24, group: "appearance", keywords: ["frecency", "icons", "results", "search"], restore: ["launcher.frecencyEnabled", "launcher.showIcons", "launcher.showDescriptions", "launcher.resultCount", "launcher.mostUsedGridSize"] },
    applications: { icon: "applications-other", order: 30, group: "apps", keywords: ["autostart", "browser", "calendar", "mail", "messenger", "video", "image", "text", "editor", "search engine", "suchmaschine", "startpage", "google"], restore: ["apps.defaults", "general.autostart", "launcher.searchUrl"] },
    screenshots: { icon: "video-x-generic", order: 32, group: "apps", keywords: ["capture", "grim", "png", "jpeg", "webp", "clipboard", "video", "mp4", "wf-recorder"], restore: ["screenshots"] },
    gaming: { icon: "input-gaming", order: 33, group: "apps", keywords: ["game", "steam", "proton", "fullscreen", "gamescope", "wine", "tearing", "gamemode", "performance", "library", "shader", "browser", "vivaldi"], restore: ["gaming.mode", "gaming.autoFullscreen", "gaming.autoOptimize", "gaming.hdrSession", "gaming.browserLight", "gaming.proton"] },
    ai: { icon: "applications-science-symbolic", order: 34, group: "apps", keywords: ["ollama", "gemini", "google", "chatgpt", "openai", "assistant", "model", "chat"] },
    language: { icon: "preferences-desktop-locale", order: 40, group: "input", keywords: ["locale", "date", "time", "format", "week"], restore: ["language.dateFormat", "language.timeFormat", "language.firstDayOfWeek"] },
    keyboard: { icon: "input-keyboard", order: 42, group: "input", keywords: ["keybinds", "layout", "cheatsheet", "repeat", "numlock", "mouse", "pointer", "sensitivity"], restore: ["input.repeatRate", "input.repeatDelay", "input.numlockOnBoot", "input.mouseSideButtons", "input.mouseSensitivity", "keybinds"] },
    displays: { icon: "video-display", order: 50, group: "devices", keywords: ["monitors", "workspace", "hdr", "scale", "display", "brightness", "refresh", "resolution", "color"] },
    audio: { icon: "audio-volume-high", order: 52, group: "devices", keywords: ["volume", "speakers", "microphone", "headphones", "mute", "bluetooth"] },
    network: { icon: "network-wireless", order: 54, group: "devices", keywords: ["wifi", "ethernet", "speed"] },
    bluetooth: { icon: "bluetooth", order: 56, group: "devices", keywords: ["devices", "pair", "headphones"] },
    printers: { icon: "printer", order: 57, group: "devices", keywords: ["print", "printer", "drucken", "drucker", "cups", "usb", "ipp", "airprint", "test page", "testseite"] },
    storage: { icon: "drive-harddisk", order: 70, group: "system", keywords: ["disk", "mount", "eject", "usb", "nvme", "usage", "free", "games", "files"] },
    backup: { icon: "document-save", order: 72, group: "system", keywords: ["snapper", "snapshot", "restore", "rollback", "prune", "keep"], adminOnly: true },
    firewall: { icon: "preferences-security-firewall", order: 73, group: "system", keywords: ["ufw", "rules", "allow", "deny", "port"], adminOnly: true },
    system: { icon: "system-software-update", order: 74, group: "system", keywords: ["update", "mirrors", "kernel", "hyprland", "packages"], adminOnly: true }
};

// `title` is the section's translated name. True when `needle` (lower
// case) is in the title or in one of the search words.
function matches(id, needle, title) {
    var n = String(needle || "").toLowerCase();
    if (!n.length)
    return true;
    if (String(title || "").toLowerCase().indexOf(n) !== -1)
    return true;
    var kws = (byId[id] && byId[id].keywords) || [];
    for (var i = 0; i < kws.length; i++) {
    if (String(kws[i]).toLowerCase().indexOf(n) !== -1)
        return true;
    }
    return false;
}
