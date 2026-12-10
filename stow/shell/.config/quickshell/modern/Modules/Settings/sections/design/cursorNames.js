.pragma library

// Plain names for cursor themes: the family, then what it looks like
// ("Bibata", "Rounded · Black") instead of "Bibata-Modern-Classic".
// look: [translation keys] joined with " · ".

var families = [
    { re: /^bibata-modern-(.+)$/i, family: "Bibata", shape: "rounded" },
    { re: /^bibata-original-(.+)$/i, family: "Bibata", shape: "pointed" },
    { re: /^adwaita$/i, family: "Adwaita (GNOME)", shape: "classic", color: "black" },
    { re: /^breeze_cursors$/i, family: "Breeze (KDE)", shape: "classic", color: "black" },
    { re: /^breeze_(light|snow)$/i, family: "Breeze (KDE)", shape: "classic", color: "white" },
    { re: /^capitaine-cursors(-light)?$/i, family: "Capitaine", shape: "rounded" },
    { re: /^phinger-cursors(-light|-dark)?$/i, family: "Phinger", shape: "rounded" },
    { re: /^hackneyed/i, family: "Hackneyed", shape: "classic" },
    { re: /^vimix-(white-)?cursors$/i, family: "Vimix", shape: "rounded" },
    { re: /^(dmz-white)$/i, family: "DMZ", shape: "classic", color: "white" },
    { re: /^(dmz-aa)$/i, family: "DMZ", shape: "classic", color: "black" }
];

// Colour words in theme ids and comments.
function colorOf(text) {
    var t = String(text || "").toLowerCase();
    if (/amber|yellow|gold/.test(t))
        return "amber";
    if (/ice|white|light|snow/.test(t))
        return "white";
    if (/classic|black|dark/.test(t))
        return "black";
    return "";
}

function humanize(id) {
    return String(id || "").replace(/[-_]+/g, " ").replace(/\b([a-z])/g, function (m) {
        return m.toUpperCase();
    }).trim();
}

// { family, look: ["settings.cursorLook.rounded", ...] }
function describe(theme) {
    var id = String(theme.id || "");
    for (var i = 0; i < families.length; i++) {
        var f = families[i];
        var m = f.re.exec(id);
        if (!m)
            continue;
        var color = f.color || colorOf(m[1] || id) || colorOf(theme.comment);
        var look = ["settings.cursorLook." + f.shape];
        if (color)
            look.push("settings.cursorLook." + color);
        return { family: f.family, look: look };
    }
    var name = String(theme.name || "").trim();
    var c = colorOf(id + " " + name + " " + (theme.comment || ""));
    return { family: name.length && name !== id ? name : humanize(id),
        look: c ? ["settings.cursorLook." + c] : [] };
}

// Families together; within one, rounded before pointed, then black,
// white, amber.
var lookRank = { rounded: 0, pointed: 1, classic: 2, black: 0, white: 1, amber: 2 };

function _rank(look) {
    var shape = 9, color = 9;
    for (var i = 0; i < look.length; i++) {
        var k = look[i].replace("settings.cursorLook.", "");
        if (k === "rounded" || k === "pointed" || k === "classic")
            shape = lookRank[k];
        else if (lookRank[k] !== undefined)
            color = lookRank[k];
    }
    return shape * 10 + color;
}

function sorted(list) {
    return list.slice().sort(function (a, b) {
        var da = describe(a), db = describe(b);
        if (da.family !== db.family)
            return da.family.localeCompare(db.family);
        return _rank(da.look) - _rank(db.look);
    });
}
