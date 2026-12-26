.pragma library

// The gaps after "Hide UI" is switched (Services/HideUi), or null when they
// stay. now: { gapsOut, gapsVertical, shown }; shown is [] or the
// [gapsOut, gapsVertical] from before hiding.
function next(now, hide) {
    var side = now.gapsOut, vert = now.gapsVertical;
    var shown = now.shown || [];
    if (hide) {
        // Already 0 (bar and dock were brought back in Settings): what
        // was remembered still counts.
        if (side === 0 && vert === 0)
            return null;
        return { gapsOut: 0, gapsVertical: 0, shown: [side, vert] };
    }
    if (shown.length !== 2)
        return null;
    // A gap changed in Settings while hidden wins.
    return {
        gapsOut: side === 0 ? Number(shown[0]) : side,
        gapsVertical: vert === 0 ? Number(shown[1]) : vert,
        shown: []
    };
}
