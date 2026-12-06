pragma Singleton

import Quickshell
import QtQuick

// The Imageviewer's only door to the disk: scripts/viewer-io.sh, one job
// at a time and in order (JsonJobs).
Singleton {
    id: root

    readonly property bool busy: jobs.busy

    function run(args: var, done: var) {
        jobs.run(args, null, done);
    }

    // The same, with `input` on the helper's stdin (the edit mode's marks).
    function runInput(args: var, input: string, done: var) {
        jobs.run(args, input, done);
    }

    JsonJobs {
        id: jobs
        script: "viewer-io.sh"
        tag: "ViewerIo"
    }
}
