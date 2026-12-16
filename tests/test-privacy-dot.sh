#!/usr/bin/env bash
# Privacy dot (Services/privacyStreams.js): which PipeWire streams count
# as the microphone, a camera or a shared screen; and privacy-camera.sh
# answers with a JSON list.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
JS="$ROOT/stow/shell/.config/quickshell/modern/Services/privacyStreams.js"

if grep -v '^\.pragma' "$JS" | node -e '
    let src = ""; process.stdin.on("data", d => src += d);
    process.stdin.on("end", () => { eval(src);
        function check(cond, what) { if (!cond) { console.error(what); process.exit(1); } }
        const mic = (app, extra) => ({ props: Object.assign({ "media.class": "Stream/Input/Audio", "application.name": app }, extra || {}) });
        let r = scan([mic("Discord"), mic("Discord"), mic("Quickshell", { "application.process.binary": "quickshell" }),
            mic("Meter", { "stream.monitor": "true" }), { props: { "media.class": "Stream/Output/Audio", "application.name": "Spotify" } }]);
        check(r.mic.join() === "Discord" && !r.sharing, "mic: Discord once, not the shell, not monitors, not playback");
        r = scan([Object.assign(mic("Zoom"), { corked: true })]);
        check(r.mic.length === 0, "a paused recording is not in use");
        const vid = app => ({ props: { "media.class": "Stream/Input/Video", "application.name": app } });
        r = scan([vid("Firefox")]);
        check(r.camera.join() === "Firefox" && r.screen.length === 0, "video without a portal source is a camera");
        r = scan([vid("Firefox"), { props: { "media.class": "Video/Source", "node.name": "xdph-streaming-0" } }]);
        check(r.sharing && r.screen.join() === "Firefox" && r.camera.length === 0, "with a portal source it is screen sharing");
        r = scan([{ props: { "media.class": "Video/Source", "node.name": "v4l2_input.pci-0000" } }]);
        check(!r.sharing && r.camera.length === 0, "an idle camera device is not in use");
        // A click on an app finds its window: the stream pids, then the
        // nearest parent with a window (Discord voice runs in a helper).
        r = scan([mic("WEBRTC VoiceEngine", { "application.process.id": "4242" }), mic("WEBRTC VoiceEngine", { "application.process.id": "4243" })]);
        check(JSON.stringify(r.pids) === JSON.stringify({ "WEBRTC VoiceEngine": [4242, 4243] }), "the processes of each app are kept");
        const entries = [{ kind: "tray", pid: 4000, pids: [4000] }, { kind: "window", pid: 4000, pids: [4000], address: "0xd1" },
            { kind: "window", pid: 9, pids: [9], address: "0xother" }];
        check(ownerOf([[4242, 4100, 4000, 1]], entries).address === "0xd1", "the parent with a window wins over its tray icon");
        check(ownerOf([[4242, 4100, 1]], entries) === null, "no window: nothing to show");
        check(ownerOf([[77, 4000]], [{ kind: "tray", pid: 4000, pids: [] }]).kind === "tray", "a tray icon when there is no window");
    });
'; then
    echo "test-privacy-dot: ok microphone, camera and screen sharing; a click finds the app's window"
else
    echo "test-privacy-dot: FAIL streams" >&2
    exit 1
fi

out="$("$ROOT/scripts/privacy-camera.sh")"
if python3 -c 'import json,sys; d=json.loads(sys.argv[1]); assert isinstance(d, list) and all(isinstance(x, dict) and "name" in x and "pids" in x for x in d)' "$out"; then
    echo "test-privacy-dot: ok camera check answers a list of names with their processes"
else
    echo "test-privacy-dot: FAIL camera: $out" >&2
    exit 1
fi

# privacy-owner.sh: each pid followed by its parents.
out="$("$ROOT/scripts/privacy-owner.sh" "$$" nonsense)"
if python3 -c 'import json,sys; d=json.loads(sys.argv[1]); assert len(d) == 1 and d[0][0] == int(sys.argv[2]) and d[0][1] == int(sys.argv[3])' "$out" "$$" "$PPID"; then
    echo "test-privacy-dot: ok a process leads to its parents"
else
    echo "test-privacy-dot: FAIL owner chain: $out" >&2
    exit 1
fi
