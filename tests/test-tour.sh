#!/usr/bin/env bash
# First-run tour (Services/tourSteps.js): about seven minutes at most, the
# trackpad step only with a touchpad, every step translated, and every
# shortcut it shows exists.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
JS="$ROOT/stow/shell/.config/quickshell/modern/Services/tourSteps.js"
TR="$ROOT/stow/modern/.config/modern/translations"
DEF="$ROOT/stow/modern/.config/modern/config.default.json"

if grep -v '^\.pragma' "$JS" | node -e '
    const fs = require("fs");
    let src = ""; process.stdin.on("data", d => src += d);
    process.stdin.on("end", () => { eval(src);
        function check(cond, what) { if (!cond) { console.error(what); process.exit(1); } }
        const all = forDevice(true), desk = forDevice(false);
        check(all.length === desk.length + 1 && !desk.some(s => s.id === "trackpad"), "trackpad only with a touchpad");
        check(minutes(pages(all), 8) <= 7, "about seven minutes at most");
        check(all[0].id === "welcome" && all[all.length - 1].id === "manual", "starts with welcome, ends with the manual");
        const binds = JSON.parse(fs.readFileSync(process.argv[1], "utf8")).keybinds;
        for (const lang of ["en", "de"]) {
            const t = JSON.parse(fs.readFileSync(process.argv[2] + "/" + lang + ".json", "utf8")).tour;
            for (const s of all) {
                check(t[s.id] && t[s.id].title, lang + " misses tour." + s.id + ".title");
                if (s.parts)
                    for (const p of s.parts)
                        check(t[s.id][p], lang + " misses tour." + s.id + "." + p);
                else
                    check(t[s.id].body, lang + " misses tour." + s.id + ".body");
                for (const k of s.keys)
                    check(binds[k], s.id + ": no keybinds." + k);
            }
        }
    });
' "$DEF" "$TR"; then
    echo "test-tour: ok steps, parts, length, translations and shortcuts"
else
    echo "test-tour: FAIL" >&2
    exit 1
fi

# Every Settings page a part opens exists, and so does the store category.
Q="$ROOT/stow/shell/.config/quickshell/modern"
if node -e '
    const fs = require("fs");
    const parts = fs.readFileSync(process.argv[1], "utf8");
    const index = fs.readFileSync(process.argv[2], "utf8");
    const ids = JSON.parse(index.match(/var ids = (\[[^\]]*\])/)[1]);
    const pages = [...parts.matchAll(/"[a-zA-Z]+\.[a-zA-Z]+": "([a-z]+)"/g)].map(m => m[1]);
    const bad = pages.filter(p => ids.indexOf(p) < 0);
    if (!pages.length || bad.length) { console.error("unknown pages: " + bad); process.exit(1); }
    const cats = JSON.parse(fs.readFileSync(process.argv[3], "utf8")).categories.map(c => c.id);
    if (cats.indexOf("graphics") < 0) { console.error("no graphics category"); process.exit(1); }
' "$Q/Services/TourParts.qml" "$Q/Commons/settingsIndex.js" "$ROOT/stow/modern/.config/modern/store/catalog.json"; then
    echo "test-tour: ok every page and category a part opens exists"
else
    echo "test-tour: FAIL a part opens a page that does not exist" >&2
    exit 1
fi
