#!/usr/bin/env bash
# First-run tour (Services/tourSteps.js): under five minutes, the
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
        check(all.length * 17 <= 300 && minutes(all.length, 17) <= 5, "under five minutes");
        check(all[0].id === "welcome" && all[all.length - 1].id === "manual", "starts with welcome, ends with the manual");
        const binds = JSON.parse(fs.readFileSync(process.argv[1], "utf8")).keybinds;
        for (const lang of ["en", "de"]) {
            const t = JSON.parse(fs.readFileSync(process.argv[2] + "/" + lang + ".json", "utf8")).tour;
            for (const s of all) {
                check(t[s.id] && t[s.id].title && t[s.id].body, lang + " misses tour." + s.id);
                for (const k of s.keys)
                    check(binds[k], s.id + ": no keybinds." + k);
            }
        }
    });
' "$DEF" "$TR"; then
    echo "test-tour: ok steps, length, translations and shortcuts"
else
    echo "test-tour: FAIL" >&2
    exit 1
fi
