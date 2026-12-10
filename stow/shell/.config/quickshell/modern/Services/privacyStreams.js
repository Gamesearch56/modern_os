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
// Returns { mic: [names], camera: [names], screen: [names], sharing: bool }.
function scan(nodes) {
    var mic = [], video = [], sharing = false;
    function add(list, name) {
        if (name.length && list.indexOf(name) < 0)
            list.push(name);
    }
    for (var i = 0; i < nodes.length; i++) {
        var p = nodes[i].props || {};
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
        sharing: sharing
    };
}
