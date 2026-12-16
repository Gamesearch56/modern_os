.pragma library

// What is using the microphone, camera or screen, from PipeWire node
// properties. Kept apart so tests can feed it plain objects.

// Shell parts that read the microphone themselves (level meters) do not count.
var OWN = /^(quickshell|qs|pavucontrol|pwvucontrol|wireplumber|pipewire)$/i;

function appName(p) {
    return String(p["application.name"] || p["application.process.binary"]
        || p["node.description"] || p["node.name"] || "").trim();
}

function isScreenSource(p) {
    var cls = String(p["media.class"] || "");
    var hay = [p["node.name"], p["application.name"], p["application.process.binary"]].join(" ");
    return cls === "Video/Source" && /xdph|xdg-desktop-portal|screencast|screen-cast/i.test(hay);
}

// nodes: [{ props, corked }] (props = PipeWire properties).
// Returns { mic: [names], camera: [names], screen: [names], sharing: bool,
// pids: { name: [process ids] } } — the pids lead a click to the window.
function scan(nodes) {
    var mic = [], video = [], sharing = false, pids = {};
    var current = null;
    function add(list, name) {
        if (!name.length)
            return;
        if (list.indexOf(name) < 0)
            list.push(name);
        var pid = Number(current && current["application.process.id"]);
        if (pid > 0) {
            var l = pids[name] = pids[name] || [];
            if (l.indexOf(pid) < 0)
                l.push(pid);
        }
    }
    for (var i = 0; i < nodes.length; i++) {
        var p = nodes[i].props || {};
        current = p;
        var cls = String(p["media.class"] || "");
        var bin = String(p["application.process.binary"] || "");
        if (isScreenSource(p)) {
            sharing = true;
            continue;
        }
        if (cls === "Stream/Input/Audio") {
            if (OWN.test(bin) || OWN.test(String(p["application.name"] || "")))
                continue;
            if (String(p["stream.monitor"] || "") === "true")
                continue;
            if (nodes[i].corked)
                continue;
            add(mic, appName(p));
            continue;
        }
        if (cls === "Stream/Input/Video")
            add(video, appName(p));
    }
    // A portal screen source means the video streams are watching the
    // screen; otherwise they are reading a camera through PipeWire.
    return {
        mic: mic,
        camera: sharing ? [] : video,
        screen: sharing ? video : [],
        sharing: sharing,
        pids: pids
    };
}

// Which taskbar entry a stream belongs to. chains: for each process of
// the stream, its pid and then its parents' ([[pid, ppid, …], …]); the
// audio or capture often runs in a helper under the app's main process.
// entries: Taskbar.entries. The closest process with a window wins, a
// tray icon or a windowless process only when no window matches.
function ownerOf(chains, entries) {
    var best = null, bestRank = Infinity;
    for (var c = 0; c < (chains || []).length; c++) {
        var chain = chains[c] || [];
        for (var depth = 0; depth < chain.length; depth++) {
            var pid = Number(chain[depth]);
            for (var e = 0; e < (entries || []).length; e++) {
                var ent = entries[e];
                var has = Number(ent.pid) === pid || (ent.pids || []).map(Number).indexOf(pid) >= 0;
                if (!has)
                    continue;
                var rank = (ent.kind === "window" ? 0 : 1000) + depth;
                if (rank < bestRank) {
                    best = ent;
                    bestRank = rank;
                }
            }
        }
    }
    return best;
}
