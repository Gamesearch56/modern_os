import Quickshell
import Quickshell.Io
import QtQuick
import "../Commons"

Item {
    id: run

    required property var undo
    property string err: ""

    function start(payload: string) {
        run.err = "";
        proc.command = [Paths.script("files-ops.sh"), "apply", payload];
        proc.running = true;
    }

    Connections {
        target: FilesProgress
        function onCancel(who: string) {
            if (who === "undo")
                FilesProgress.stop(proc);
        }
    }

    Process {
        id: proc
        running: false
        stdout: StdioCollector { id: outBuf }
        stderr: SplitParser {
            onRead: (line) => { run.err = FilesProgress.take("undo", line, run.err); }
        }
        onExited: (code) => {
            const out = String(outBuf.text || "");
            const halted = FilesProgress.stopped(out);
            run.undo.playing = false;
            FilesProgress.finish("undo");
            if (halted) {
                run.undo._keep();
                return;
            }
            if (code !== 0) {
                run.undo._keep();
                Files.failed(run.err || "refused");
                return;
            }
            let entry = run.undo._entry;
            try { entry = JSON.parse(out); } catch (e) { entry = run.undo._entry; }
            run.undo._done(entry);
        }
    }
}
