.pragma library

// Night light schedule math, kept apart so tests can run it with node.

// "21:30" -> minutes after midnight, or -1 when it isn't a time.
function minutes(text) {
    var m = /^(\d{1,2}):(\d{2})$/.exec(String(text || "").trim());
    if (!m)
        return -1;
    var h = Number(m[1]), min = Number(m[2]);
    if (h > 23 || min > 59)
        return -1;
    return h * 60 + min;
}

// Is `now` (minutes after midnight) inside from..to? The window may run
// past midnight (21:00 to 07:00). Equal times mean never.
function inWindow(now, from, to) {
    if (from < 0 || to < 0 || from === to)
        return false;
    if (from < to)
        return now >= from && now < to;
    return now >= from || now < to;
}

// Times for the settings list: every half hour, "00:00" to "23:30".
function choices() {
    var out = [];
    for (var i = 0; i < 48; i++) {
        var h = Math.floor(i / 2);
        var t = (h < 10 ? "0" : "") + h + (i % 2 ? ":30" : ":00");
        out.push({ value: t, titleValue: t });
    }
    return out;
}
