import Quickshell
import QtQuick
import "../Commons"

Item {
    function take(text: string) {
        let info = null;
        try { info = JSON.parse(text || "{}"); } catch (e) { Files._holdOpen = false; return; }
        if (!info || !info.path)
            return;
        const hold = Files._holdOpen;
        Files._holdOpen = false;
        if (info.dir && !info.link) {
            if (Files.path !== info.path || Files.place !== "folder")
                Files.go(info.path, true);
            return;
        }
        const slash = info.path.lastIndexOf("/");
        const parent = slash > 0 ? info.path.slice(0, slash) : "/";
        if (Files.path !== parent || Files.place !== "folder")
            Files.go(parent, true);
        Files.selected = [info.path];
        if (hold || !info.canRead)
            return;
        Quickshell.execDetached([Paths.script("files-open.sh"), info.path]);
        Files.openedFile(info.path);
    }
}
