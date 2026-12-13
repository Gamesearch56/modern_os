pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

// Opens a file in its app: a picture in the Imageviewer, a video in the
// Mediaplayer. open() starts in edit mode (Files context menu), view()
// in view mode (the screenshot and recording notifications).
// scripts/edit-open.sh decides; a file it cannot edit (it answers 3) is
// shown in the file manager instead, as the notification always did.
Singleton {
    id: root

    // Pictures the Imageviewer can draw into and write back
    // (scripts/lib/viewer_formats.py, without GIF: it would keep one frame).
    readonly property string _images: "|bmp|jfif|jpe|jpeg|jpg|pbm|pgm|png|pnm|ppm|tga|tif|tiff|webp|"
    // Videos the Mediaplayer plays (scripts/lib/player_formats.py).
    readonly property string _videos: "|3gp|avi|flv|m2ts|m4v|mkv|mov|mp4|mpeg|mpg|mts|ogv|ts|webm|wmv|"
    property string _path: ""

    function _ext(path: string): string {
        const base = String(path || "").slice(String(path || "").lastIndexOf("/") + 1);
        const dot = base.lastIndexOf(".");
        return dot > 0 ? base.slice(dot + 1).toLowerCase() : "";
    }

    function editable(path: string): bool {
        const ext = root._ext(path);
        return String(path || "").charAt(0) === "/" && ext.length > 0
            && (root._images.indexOf("|" + ext + "|") >= 0 || root._videos.indexOf("|" + ext + "|") >= 0);
    }

    function open(path: string) {
        root._start(path, false);
    }

    function view(path: string) {
        root._start(path, true);
    }

    function _start(path: string, viewOnly: bool) {
        let p = String(path || "");
        if (p.indexOf("file://") === 0)
            p = decodeURIComponent(p.slice(7));
        if (p.charAt(0) !== "/")
            return;
        if (proc.running) {
            Apps.openInFileManager(p);
            return;
        }
        root._path = p;
        proc.command = viewOnly ? [Paths.script("edit-open.sh"), "--view", p] : [Paths.script("edit-open.sh"), p];
        proc.running = true;
    }

    Process {
        id: proc
        running: false
        onExited: (code) => {
            if (code !== 0)
                Apps.openInFileManager(root._path);
            root._path = "";
        }
    }
}
