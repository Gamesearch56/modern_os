.pragma library

// Toplevels hosted by the shell use its window class. These titles are
// the applications; anything else with that class is bar chrome.
var APP_TITLES = {
    "modern.settings": true,
    "modern.files": true,
    "modern.store": true,
    "modern.bugreport": true,
    "modern.wallpaper": true,
    "modern.cheatsheet": true,
    "modern.wallpaper-provider": true,
    "modern.quicklook": true
};

function isAppTitle(title) {
    return APP_TITLES[String(title || "")] === true;
}

function isChrome(cls, title) {
    if (String(cls || "").toLowerCase().indexOf("quickshell") === -1)
        return false;
    return !isAppTitle(title);
}
