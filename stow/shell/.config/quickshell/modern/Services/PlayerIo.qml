pragma Singleton

import Quickshell
import QtQuick

// The Mediaplayer's only door to the disk: scripts/player-io.sh, one job
// at a time and in order (JsonJobs). Playback reads the file through Qt
// Multimedia, never through here.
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
        script: "player-io.sh"
        tag: "PlayerIo"
    }
}
