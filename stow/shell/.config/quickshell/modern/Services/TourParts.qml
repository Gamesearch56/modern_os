// What each part of a tour step opens inside its app (Services/Tour):
// a Settings page, a Files menu, a launcher search, a capture tool, a
// store category. Next walks the parts; the step's app stays open.
import QtQuick
import "../Commons"

QtObject {
    id: root

    // Files' view before the tour showed the other one.
    property string _filesView: ""

    // Parts that are a Settings page: step.part -> section id.
    readonly property var _pages: ({
        "customize.design": "design", "customize.bar": "bar", "customize.dock": "dock",
        "customize.launcher": "launcher",
        "settings.apps": "applications", "settings.network": "network",
        "settings.bluetooth": "bluetooth", "settings.printers": "printers",
        "settings.keyboard": "keyboard", "settings.privacy": "privacy",
        "settings.backup": "backup", "settings.update": "system",
        "phoneAi.phone": "phone", "phoneAi.ai": "ai"
    })

    // Launcher parts type into the search field like the user would.
    readonly property var _queries: ({
        "search": "", "calc": "=12*7+3", "emoji": ":smile", "files": "/Down", "web": "?ModernOS"
    })

    function enter(step: string, part: string) {
        const key = step + "." + part;
        if (root._pages[key] !== undefined) {
            Settings.openAt(root._pages[key], "");
            return;
        }
        switch (step) {
        case "launcher":
            if (part === "apps")
                Launcher.showApps();
            else
                Launcher.demo(root._queries[part] || "");
            break;
        case "files":
            // Opens that toolbar menu and lights up its button ("view" only
            // lights up the view button).
            Files.tourMenu = ["new", "sort", "details", "view"].indexOf(part) >= 0 ? part : "";
            if (part === "view") {
                root._filesView = Files.view;
                Files.setView(Files.view === "grid" ? "list" : "grid");
            }
            break;
        case "screenshots":
            Screenshot.tool = part === "capture" ? "screenshot" : part === "record" ? "recording" : part;
            break;
        case "store":
            if (part === "search")
                Store.setQuery(I18n.t("tour.store.searchWord"));
            else
                Store.setCategory(part === "category" ? "graphics" : part === "installed" ? "installed" : "discover");
            break;
        }
    }

    function leave(step: string, part: string) {
        switch (step) {
        case "launcher":
            Launcher.demo("");
            break;
        case "files":
            Files.tourMenu = "";
            if (part === "view" && root._filesView.length && Files.view !== root._filesView)
                Files.setView(root._filesView);
            root._filesView = "";
            break;
        case "screenshots":
            Screenshot.tool = "screenshot";
            break;
        case "store":
            if (part === "search")
                Store.setQuery("");
            break;
        }
    }
}
