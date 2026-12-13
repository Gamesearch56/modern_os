.pragma library

// Alt+Tab order: most recently used first. Kept apart for tests.

function key(address) {
    var a = String(address || "").toLowerCase().replace(/^0x/, "");
    return a.length ? "0x" + a : "";
}

// Put `address` at the front of `recent` (addresses, newest first).
function touch(recent, address) {
    var k = key(address);
    if (!k.length)
        return recent;
    var out = [k];
    for (var i = 0; i < recent.length && out.length < 200; i++) {
        if (recent[i] !== k)
            out.push(recent[i]);
    }
    return out;
}

// windows: [{ address, history }] where history is Hyprland's
// focusHistoryID (0 = focused) or -1 when unknown. Windows we saw focused
// come first in that order, the rest by Hyprland's history, then as given.
function order(windows, recent) {
    var rank = {};
    for (var i = 0; i < recent.length; i++)
        rank[recent[i]] = i;
    var list = windows.map(function (w, n) {
        var k = key(w.address);
        return {
            w: w,
            r: rank[k] !== undefined ? rank[k] : 100000,
            h: w.history >= 0 ? w.history : 100000,
            n: n
        };
    });
    list.sort(function (a, b) {
        return (a.r - b.r) || (a.h - b.h) || (a.n - b.n);
    });
    return list.map(function (x) { return x.w; });
}

// Where the first Tab lands: the window before the current one.
function startIndex(count, forward) {
    if (count <= 1)
        return 0;
    return forward ? 1 : count - 1;
}

function step(index, count, delta) {
    if (count <= 0)
        return 0;
    return ((index + delta) % count + count) % count;
}
