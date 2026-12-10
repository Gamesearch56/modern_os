.pragma library

// Pure helpers for the launcher's typed searches: prefixes, emoji, open
// windows, web search and Settings pages. No I/O here; Services read
// the files and Modules/Launcher shows the rows.

// The text after `prefix`, trimmed, or null when the text does not start
// with it. An empty prefix never matches (that is the app search).
function body(text, prefix) {
    var p = String(prefix === undefined || prefix === null ? "" : prefix);
    var t = String(text || "");
    if (!p.length || t.indexOf(p) !== 0)
        return null;
    return t.slice(p.length).trim();
}

// emoji-test.txt from Unicode: "1F600 ; fully-qualified # 😀 E1.0 grinning face".
// Keeps fully-qualified emoji without a skin tone, so each picture is
// listed once; `group` is the "# group:" heading it stands under.
function parseEmoji(text) {
    var out = [];
    var group = "";
    var lines = String(text || "").split("\n");
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i];
        if (line.indexOf("# group:") === 0) {
            group = line.slice(8).trim();
            continue;
        }
        if (!line.length || line.charAt(0) === "#")
            continue;
        var m = /;\s*fully-qualified\s*#\s*(\S+)\s+E\d+\.\d+\s+(.+)$/.exec(line);
        if (!m)
            continue;
        var name = m[2].trim();
        if (name.indexOf("skin tone") !== -1)
            continue;
        out.push({ emoji: m[1], name: name, group: group });
    }
    return out;
}

// Best matches first: name starts with the words, then a word starts
// with them, then they appear anywhere. Every typed word must match.
function searchEmoji(list, needle, limit) {
    var words = String(needle || "").toLowerCase().split(/\s+/).filter(function (w) { return w.length; });
    if (!words.length)
        return [];
    var scored = [];
    for (var i = 0; i < list.length; i++) {
        var name = list[i].name.toLowerCase();
        var hay = name + " " + String(list[i].group || "").toLowerCase();
        var all = true;
        for (var w = 0; w < words.length; w++) {
            if (hay.indexOf(words[w]) === -1) {
                all = false;
                break;
            }
        }
        if (!all)
            continue;
        var first = words[0];
        var score = name.indexOf(first) === 0 ? 3 : (new RegExp("\\b" + first.replace(/[^a-z0-9]/g, "")).test(name) ? 2 : 1);
        scored.push({ item: list[i], score: score, index: i });
    }
    scored.sort(function (a, b) { return b.score - a.score || a.index - b.index; });
    return scored.slice(0, limit || 8).map(function (s) { return s.item; });
}

// Windows whose title or app matches every typed word.
function searchWindows(entries, needle, limit) {
    var words = String(needle || "").toLowerCase().split(/\s+/).filter(function (w) { return w.length; });
    var out = [];
    for (var i = 0; i < (entries || []).length; i++) {
        var e = entries[i];
        if (!e || e.kind !== "window")
            continue;
        var hay = (String(e.title || "") + " " + String(e.cls || "")).toLowerCase();
        var all = true;
        for (var w = 0; w < words.length; w++) {
            if (hay.indexOf(words[w]) === -1) {
                all = false;
                break;
            }
        }
        if (all)
            out.push(e);
    }
    return out.slice(0, limit || 8);
}

// Matches the first engine in Commons/searchEngines.js.
var STARTPAGE = "https://www.startpage.com/sp/search?query=%s";

// The search address for `query`; "%s" in the template takes it.
function webUrl(template, query) {
    var t = String(template || STARTPAGE);
    if (t.indexOf("%s") === -1 || !/^https:\/\//.test(t))
        t = STARTPAGE;
    return t.replace("%s", encodeURIComponent(String(query || "")));
}

// Settings pages for `needle` (at least two letters). `titleOf(id)` gives
// the translated name, `matches(id, needle, title)` is settingsIndex.js's.
function settingsPages(ids, needle, titleOf, matches, allowed) {
    var n = String(needle || "").trim().toLowerCase();
    if (n.length < 2)
        return [];
    var out = [];
    for (var i = 0; i < ids.length; i++) {
        var id = ids[i];
        if (allowed && !allowed(id))
            continue;
        var title = titleOf(id);
        if (matches(id, n, title))
            out.push({ id: id, title: title, exact: title.toLowerCase().indexOf(n) === 0 });
    }
    out.sort(function (a, b) { return (b.exact ? 1 : 0) - (a.exact ? 1 : 0); });
    return out.slice(0, 3);
}
